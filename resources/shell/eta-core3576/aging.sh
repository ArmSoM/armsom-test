#!/bin/bash
# ETA-CORE3576 独立老化入口，沿用原有的五项 DDR 测试。
grep -zFxq "eta,core3576" /proc/device-tree/compatible || { echo "ERROR: expected ETA-CORE3576"; exit 2; }
# Supervise one independent two-hour DDR aging item.
set -uo pipefail
export LC_ALL=C
mode=${1:-}
case "$mode" in 1|2|3|4|5) ;; *) echo 'Usage: aging.sh {1|2|3|4|5}'; exit 2;; esac
duration=7200
stall_limit=300
outcome=ERROR
reason='Unexpected termination'
start=0
elapsed=0
mem_pid=0
stress_pid=0
mem_loops=0
stress_done=0
count=0
old_governor=''
old_freq=''
use_mem=0; use_stress=0; use_scale=0
case "$mode" in 1) use_mem=1;; 2) use_stress=1;; 3) use_scale=1;; 4) use_mem=1; use_stress=1;; 5) use_mem=1; use_stress=1; use_scale=1;; esac
error() { reason="$*"; outcome=ERROR; echo "ERROR: $reason"; exit 2; }
fail() { reason="$*"; outcome=FAIL; echo "FAIL: $reason"; exit 1; }
clock_now() { local uptime rest; read -r uptime rest < /proc/uptime; now=${uptime%.*}; }
[[ $EUID == 0 ]] || error 'Run as root (sudo -n must be permitted).'
command -v flock >/dev/null || error 'flock is missing'
exec 9>/run/armsom-ddr-aging.lock || error 'Cannot open test lock'
flock -n 9 || error 'Another DDR aging test is already running.'
(( !use_mem )) || command -v memtester >/dev/null || error 'memtester is missing'
(( !use_stress )) || command -v stressapptest >/dev/null || error 'stressapptest is missing'
dmc=/sys/class/devfreq/dmc
if (( use_scale )); then
    [[ -r $dmc/governor && -w $dmc/governor && -r $dmc/available_frequencies ]] || error 'DDR devfreq interface is unavailable'
    old_governor=$(cat "$dmc/governor") || error 'Cannot read DDR governor'
    old_freq=$(cat "$dmc/cur_freq") || error 'Cannot read DDR frequency'
    read -ra freqs < "$dmc/available_frequencies"
    (( ${#freqs[@]} )) || error 'No DDR frequencies available'
    for freq in "${freqs[@]}"; do [[ $freq =~ ^[0-9]+$ ]] || error 'Invalid DDR frequency'; done
fi
log_dir=/data/rockchip-test/aging/$(date +%Y%m%d-%H%M%S)-$$-mode$mode
mkdir -p "${log_dir%/*}" || error "Cannot create aging log root"
mkdir "$log_dir" || error "Cannot create log directory"
declare -A offsets=() seen=() last_progress=()
last_source=''
flush_logs() {
    local name size bytes
    for name in memtester stressapptest ddr-scaling; do
        [[ -v offsets[$name] ]] || continue
        size=$(stat -c %s "$log_dir/$name.log") || return 1
        bytes=$((size-offsets[$name]))
        (( bytes >= 0 )) || return 1
        if (( bytes > 0 )); then
            if (( use_mem+use_stress+use_scale > 1 )) && [[ $last_source != "$name" ]]; then
                printf '\n--- %s ---\n' "$name"
                last_source=$name
            fi
            # Read exactly this snapshot; later writes are streamed next time.
            dd if="$log_dir/$name.log" iflag=skip_bytes,count_bytes skip="${offsets[$name]}" count="$bytes" status=none || return 1
            last_progress[$name]=$now
            offsets[$name]=$size
        fi
    done
}
stop_worker() {
    local pid=$1
    (( pid > 0 )) || return 0
    sent_term=0
    if ! kill -TERM "$pid" 2>/dev/null; then wait "$pid"; return; fi
    sent_term=1
    for _ in {1..20}; do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.1
    done
    if kill -0 "$pid" 2>/dev/null; then kill -KILL "$pid" 2>/dev/null || true; fi
    wait "$pid" 2>/dev/null
}

# A new worker runs exactly one loop. Never use an earlier loop's summary.
check_mem() {
    local rc=$1 partial=$2 result
    result=$(tail -c "+$((mem_offset+1))" "$log_dir/memtester.log" |
        awk -v mb="$memory" -v partial="$partial" '
        BEGIN {
            tests = "Stuck Address|Random Value|Compare XOR|Compare SUB|Compare MUL|Compare DIV|" \
                    "Compare OR|Compare AND|Sequential Increment|Solid Bits|Block Sequential|" \
                    "Checkerboard|Bit Spread|Bit Flip|Walking Ones|Walking Zeroes|8-bit Writes|16-bit Writes"
            n = split(tests, names, /[|]/)
        }
        { sub(/\r$/, "") }
        # This optional Rockchip register probe can fall back to a default bus width.
        !loop && $0 == "Failed to mmap /dev/mem" { next }
        /FAILURE:|FAIL:|Status:[[:space:]]*FAIL|had found [1-9][0-9]* failure/ { bad = 1 }
        /[Ff]ailed|ERROR:|[Uu]nlocked/ { invalid = 1 }
        /^want [0-9]+MB \([0-9]+ bytes\)$/ {
            if ($2 == mb "MB" && substr($3,2)+0 == mb * 1048576) want++
        }
        /^got +[0-9]+MB \([0-9]+ bytes\), trying mlock \.\.\.locked\.$/ {
            if ($2 == mb "MB" && substr($3,2)+0 == mb * 1048576) locked++
        }
        /^Loop 1\/1:$/ { loop++ }
        /^  [A-Za-z0-9]/ && /:/ {
            item = $0
            sub(/[[:space:]]*:.*/, "", item)
            sub(/^ +/, "", item)
            if (!loop || item != names[++started]) invalid = 1
            if (/: +ok$/ || /\010ok$/) done++
        }
        /^Log: had found 0 failures\.$/ { zero++; if (done != n) invalid = 1 }
        /^Status: PASS\.$/ { pass++; if (!zero) invalid = 1 }
        END {
            if (bad) print "FAIL"
            else if (invalid || want != 1 || locked != 1 || loop != 1) print "invalid test or memory lock"
            else if (partial && (!started || started > done+1 || pass || zero)) print "invalid partial loop"
            else if (!partial && (started != n || done != n || pass != 1 || zero != 1)) print "incomplete loop"
        }') || error 'Cannot read memtester log'
    [[ $result != FAIL ]] || fail 'memtester reported an error'
    (( rc == 0 || (partial && rc == 143) )) || error "memtester exited with status $rc"
    [[ -z $result ]] || error "memtester: $result"
}

check_stress() {
    local rc=$1 log="$log_dir/stressapptest.log"
    if grep -Eq 'Hardware Error:|[1-9][0-9]* hardware incidents|Status: FAIL - test discovered HW problems' "$log"; then
        fail 'stressapptest reported a hardware error'
    fi
    (( rc == 0 )) || error "stressapptest exited with status $rc"
    (( elapsed >= duration )) || error 'stressapptest ended early'
    grep -Eq 'Process Error:|Status: FAIL|exiting early|Exiting early' "$log" && error 'stressapptest did not finish normally'
    # The SDK prefixes these lines with timestamps. Count only the final stats.
    awk -v duration="$duration" '
        /Status: PASS([[:space:]]|$)/ { pass++ }
        /Stats: Completed:/ {
            summaries++
            sub(/^.*Stats: Completed: */, "")
            if ($1+0 > 0 && $2 == "in" && $3+1 >= duration &&
                /with 0 hardware incidents, 0 errors$/) valid++
        }
        END { exit !(pass == 1 && summaries == 1 && valid == 1) }
    ' "$log" || error 'Missing or invalid stressapptest summary'
}

cleanup() {
    local code=$? restored
    trap - EXIT INT TERM HUP
    stop_worker "$mem_pid"
    stop_worker "$stress_pid"
    if (( use_scale )); then
        if [[ $old_governor == userspace ]]; then
            if ! echo "$old_freq" > "$dmc/userspace/set_freq"; then code=2; outcome=ERROR; reason='Cannot restore DDR frequency'; fi
        fi
        if ! echo "$old_governor" > "$dmc/governor"; then code=2; outcome=ERROR; reason='Cannot restore DDR governor'; fi
        restored=$(cat "$dmc/governor")
        echo "DDR governor restored: $restored (original: $old_governor)"
        if [[ $restored != "$old_governor" ]]; then code=2; outcome=ERROR; reason='DDR governor restore verification failed'; fi
        if [[ $old_governor == userspace && $(cat "$dmc/cur_freq") != "$old_freq" ]]; then
            code=2; outcome=ERROR; reason='DDR frequency restore verification failed'
        fi
    fi
    flush_logs || { outcome=ERROR; reason="Failed to read test logs"; }
    clock_now
    (( start == 0 )) || elapsed=$((now-start))
    if (( code != 0 )) && [[ $outcome == PASS ]]; then outcome=ERROR; fi
    echo
    echo "Result: $outcome; reason=$reason; completed_memtester_loops=$mem_loops; verified_frequency_changes=$count"
    echo "Logs: $log_dir"
    echo "ARMSOM_AGING_RESULT mode=$mode status=$outcome duration=$duration elapsed=$elapsed"
    case "$outcome" in PASS) exit 0;; STOPPED) exit 130;; FAIL) exit 1;; *) exit 2;; esac
}
trap cleanup EXIT
trap 'outcome=STOPPED; reason="Stopped by signal before completion"; exit 130' INT TERM HUP
workers=$((use_mem+use_stress))
if (( workers )); then
    available=$(awk '/MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
    # Keep half of available RAM for the system and share the other half.
    memory=$((available/2/workers-10))
    (( memory >= 32 )) || error 'Not enough available memory'
    echo "Memory: available=${available}MB, per worker=${memory}MB, workers=$workers"
fi
prefix=()
if command -v stdbuf >/dev/null; then prefix=(stdbuf -oL -eL); fi
launch_mem() {
    mem_offset=$(stat -c %s "$log_dir/memtester.log") || error 'Cannot read memtester log'
    last_progress[memtester]=$now
    echo "CMD: memtester -e 1 ${memory}M 1 (full loop $((mem_loops+1)))"
    "${prefix[@]}" memtester -e 1 "${memory}M" 1 >> "$log_dir/memtester.log" 2>&1 &
    mem_pid=$!
}
echo "DDR aging mode=$mode; required duration=$duration seconds (2 hours)"
echo "Logs: $log_dir"
if (( use_scale )); then
    echo userspace > "$dmc/governor" || error 'Cannot select userspace governor'
    [[ -w $dmc/userspace/set_freq ]] || error 'DDR userspace frequency interface is unavailable'
    : > "$log_dir/ddr-scaling.log" || error 'Cannot create DDR log'
    offsets[ddr-scaling]=0
fi
clock_now; start=$now
if (( use_mem )); then
    offsets[memtester]=0
    : > "$log_dir/memtester.log" || error 'Cannot create memtester log'
    launch_mem
fi
if (( use_stress )); then
    : > "$log_dir/stressapptest.log" || error 'Cannot create stressapptest log'
    offsets[stressapptest]=0
    last_progress[stressapptest]=$now
    echo "CMD: stressapptest -s $duration -i 4 -C 4 -W --stop_on_errors --printsec 30 -M $memory -l $log_dir/stressapptest-detail.log"
    "${prefix[@]}" stressapptest -s "$duration" -i 4 -C 4 -W --stop_on_errors --printsec 30 -M "$memory" -l "$log_dir/stressapptest-detail.log" > "$log_dir/stressapptest.log" 2>&1 &
    stress_pid=$!
fi
while :; do
    clock_now; elapsed=$((now-start))
    flush_logs || error 'Failed to read test logs'
    if (( mem_pid > 0 )); then
        rc=0
        if ! kill -0 "$mem_pid" 2>/dev/null; then
            wait "$mem_pid" || rc=$?
            mem_pid=0
            check_mem "$rc" 0
            ((mem_loops+=1))
            echo "memtester complete loops: $mem_loops (PASS)"
            (( elapsed >= duration )) || launch_mem
        elif (( now - last_progress[memtester] >= stall_limit )); then
            error "memtester made no progress for $stall_limit seconds"
        elif (( elapsed >= duration )); then
            # Only our own SIGTERM may interrupt a healthy, unfinished last loop.
            stop_worker "$mem_pid" || rc=$?
            mem_pid=0
            check_mem "$rc" "$((sent_term && rc == 143))"
            (( rc != 0 )) || ((mem_loops+=1))
        fi
    fi
    if (( stress_pid > 0 )); then
        if ! kill -0 "$stress_pid" 2>/dev/null; then
            rc=0; wait "$stress_pid" || rc=$?; stress_pid=0
            check_stress "$rc"
            stress_done=1
            echo 'stressapptest: PASS, zero hardware incidents and errors'
        elif (( now - last_progress[stressapptest] >= stall_limit )); then
            error "stressapptest made no progress for $stall_limit seconds"
        fi
    fi
    if (( elapsed >= duration )); then
        (( !use_mem || mem_loops > 0 )) || error 'No complete memtester loop'
        if (( use_scale )); then
            (( ${#seen[@]} == ${#freqs[@]} )) || error 'Not all available DDR frequencies were verified'
        fi
        if (( !use_stress || stress_done )); then
            outcome=PASS; reason='Required duration and all checks satisfied'; exit 0
        fi
        # Allow the 7200-second stressapptest to report its final result.
        (( elapsed < duration+30 )) || error 'stressapptest did not finish normally'
    elif (( use_scale )); then
        # Visit every available frequency, then repeat; no frequency is skipped.
        freq=${freqs[count % ${#freqs[@]}]}
        echo "$freq" > "$dmc/userspace/set_freq" || error 'DDR frequency write failed'
        current=$(cat "$dmc/cur_freq") || error 'Cannot read DDR frequency'
        if [[ $current != "$freq" ]]; then
            echo "ddr freq: failed change to $freq HZ, now $current Hz" >> "$log_dir/ddr-scaling.log"
            fail 'DDR frequency verification failed'
        fi
        printf 'cnt: %s, ddr freq: success change to %s Hz\n' "$count" "$current" >> "$log_dir/ddr-scaling.log" || error 'Cannot write DDR log'
        seen[$freq]=1
        ((count+=1))
    fi
    command=''
    if IFS= read -r -t 1 command; then
        if [[ $command == stop ]]; then outcome=STOPPED; reason='Stopped by user before completion'; exit 130; fi
    else
        code=$?
        if (( code == 1 )); then outcome=STOPPED; reason='Controller closed input before completion'; exit 130; fi
    fi
done
