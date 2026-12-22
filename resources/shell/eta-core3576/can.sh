#!/bin/bash
# CN1、CN2 并接同一 can0，两台固定在工位的应答器分别响应不同的标准帧。
export LC_ALL=C
dev=can0
started=0
restore_rate=
listener=
log=

both_fail() {
    echo "[FAIL] CN1 / $dev 未测：$1"
    echo "[FAIL] CN2 / $dev 未测：$1"
    exit 1
}

cleanup() {
    local rc=$?
    if [[ -n $listener ]]; then
        if kill -0 "$listener" 2>/dev/null; then kill "$listener"; fi
        wait "$listener" 2>/dev/null || :
    fi
    if [[ -n $log ]]; then rm -f -- "$log"; fi
    if (( started )) && ! timeout 3 ip link set dev "$dev" down; then
        echo "[FAIL] CN1、CN2 / $dev 无法恢复关闭状态"
        rc=1
    fi
    if [[ -n $restore_rate ]] &&
       ! timeout 3 ip link set dev "$dev" type can bitrate "$restore_rate"; then
        echo "[FAIL] CN1、CN2 / $dev 无法恢复原速率"
        rc=1
    fi
    exit "$rc"
}

for tool in ip candump cansend timeout flock; do
    command -v "$tool" >/dev/null || both_fail "缺少 $tool"
done
exec 9>/run/lock/armsom-eta-can.lock || both_fail "无法创建测试锁"
flock -n 9 || both_fail "CAN 测试正在运行"
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
log=$(mktemp) || both_fail "无法创建接收文件"
info=$(timeout 3 ip -details link show dev "$dev") || both_fail "找不到 CAN 接口"
[[ $info == *"link/can "* ]] || both_fail "接口类型不符"
[[ $info != *LOOPBACK* && $info != *LISTEN-ONLY* ]] || both_fail "请关闭回环或只听模式"
rate=$(awk '$1=="bitrate" {print $2;exit}' <<<"$info")
if grep -Eq '^[0-9]+: can0: <([^>]*,)?UP(,|>)' <<<"$info"; then
    # 已经工作的总线不能擅自改速率或重启。
    [[ $info != *BUS-OFF* ]] || both_fail "总线处于 BUS-OFF 状态"
    [[ $rate == 500000 ]] || both_fail "当前速率 ${rate:-未知}，需要 500000 bit/s"
else
    # RK3576 初始可能显示 FD 但尚未配置数据段时序。
    if [[ $info == *dbitrate* ]]; then
        [[ $rate == 500000 ]] || both_fail "现有 CAN FD 仲裁速率与 500 kbit/s 不符"
    else
        timeout 3 ip link set dev "$dev" type can bitrate 500000 fd off ||
            both_fail "设置 500 kbit/s 失败"
        if [[ -n $rate && $rate != 0 && $rate != 500000 ]]; then restore_rate=$rate; fi
    fi
    timeout 3 ip link set dev "$dev" up || both_fail "启动失败"
    started=1
fi

exchange() {
    local jack=$1 request=$2 reply=$3 byte1=$4 byte2=$5 rc=0
    local label="$jack / $dev" expected="$reply#$byte1$byte2"
    # 先监听再发，掩码排除扩展帧和远程帧。-x 区分外部 RX 和本机 TX。
    : > "$log"
    candump -x -n 1 -T 1200 "$dev,$reply:C00007FF" > "$log" &
    listener=$!
    sleep 0.1
    if ! kill -0 "$listener" 2>/dev/null || [[ -s $log ]]; then
        echo "[FAIL] $label 监听失败或请求前已有应答，请检查工具是否在循环发送"
        rc=1
    elif ! timeout 1 cansend "$dev" "$request"; then
        echo "[FAIL] $label 发送 $request 失败"
        rc=1
    fi
    if ! wait "$listener"; then
        echo "[FAIL] $label candump 接收失败"
        rc=1
    fi
    listener=
    (( rc == 0 )) || return 1
    if [[ ! -s $log ]]; then
        echo "[FAIL] $label 未收到 $expected，请检查接线、终端电阻和自动应答"
        return 1
    fi
    # 经典 CAN 的 candump -x 输出示例：can0 RX - - 321 [2] 55 AA
    if ! awk -v id="$reply" -v a="$byte1" -v b="$byte2" '
        $1=="can0" && $2=="RX" && $5==id && $6=="[2]" && NF==8 &&
        toupper($7)==a && toupper($8)==b {ok=1} END {exit !ok}' "$log"; then
        echo "[FAIL] $label 期望外部应答 $expected，实收 $(cat "$log")"
        return 1
    fi
    echo "[PASS] $label 收到外部应答 $expected"
}

result=0
exchange CN1 123#AA55 321 55 AA || result=1
exchange CN2 124#A55A 322 5A A5 || result=1
exit "$result"
