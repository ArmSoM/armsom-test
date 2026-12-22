#!/bin/bash
# ETA-CORE3576：只检查本组网口的链路、速率和双工状态。

NET_DIR="${ETA_NET_DIR:-/sys/class/net}"
case "$1" in
    gmac0) ports=(lan1 lan2); jacks=(J7 J8); speeds=(100 100) ;;
    gmac1) ports=(lan4 lan3); jacks=(J9 J10); speeds=(100 1000) ;;
    *) echo "[FAIL] 请指定网口组 gmac0 或 gmac1"; exit 2 ;;
esac

shopt -s nullglob
changed=()
declare -A checked up_error errors detail

enable_link() {
    local dev=$1 flags msg
    # 两个 DSA 端口共用同一个主接口。主接口启用失败时不重复尝试。
    [[ -z ${checked[$dev]} ]] || return
    checked[$dev]=1
    flags=$(cat "$NET_DIR/$dev/flags" 2>/dev/null)
    if [[ ! $flags =~ ^(0x[[:xdigit:]]+|[0-9]+)$ ]]; then
        up_error[$dev]="无法读取 $dev 状态"
    elif (( (flags & 1) == 0 )); then
        if msg=$(timeout 3 ip link set dev "$dev" up 2>&1); then
            changed+=("$dev")
        else
            up_error[$dev]="${msg:-ip link set $dev up 失败或超时}"
        fi
    fi
}

restore_links() {
    local i dev msg name
    for ((i=${#changed[@]}-1; i>=0; i--)); do
        dev=${changed[i]}
        if ! msg=$(timeout 3 ip link set dev "$dev" down 2>&1); then
            for name in "${ports[@]}"; do
                if [[ $name == "$dev" || -e $NET_DIR/$name/lower_$dev ]]; then
                    errors[$name]="${errors[$name]:+${errors[$name]} }恢复 $dev 失败 ${msg:-ip 命令超时}"
                fi
            done
        fi
    done
    changed=()
}

trap restore_links EXIT
trap 'exit 1' INT TERM HUP
for name in "${ports[@]}"; do
    port="$NET_DIR/$name"
    if [[ ! -d $port ]]; then
        errors[$name]="未找到网卡"
        continue
    fi
    for lower in "$port"/lower_*; do
        master=${lower##*/lower_}
        enable_link "$master"
        if [[ -n ${up_error[$master]} ]]; then
            errors[$name]="主接口 $master 启用失败，未测链路 ${up_error[$master]}"
            continue 2
        fi
    done
    enable_link "$name"
    if [[ -n ${up_error[$name]} ]]; then
        errors[$name]="启用失败 ${up_error[$name]}"
    fi
done

# 两个端口同时等待协商，最多 5 秒。
for ((attempt=0; attempt<=25; attempt++)); do
    ready=1
    for i in "${!ports[@]}"; do
        name=${ports[i]}
        [[ -z ${errors[$name]} ]] || continue
        port="$NET_DIR/$name"
        if [[ $(cat "$port/carrier" 2>/dev/null) != 1 ]]; then
            detail[$name]="无链路，请检查网线及对端"
        else
            speed=$(cat "$port/speed" 2>/dev/null)
            duplex=$(cat "$port/duplex" 2>/dev/null)
            if [[ $speed == "${speeds[i]}" && $duplex == full ]]; then
                detail[$name]=""
                continue
            fi
            detail[$name]="实测 ${speed:-未知} Mb/s ${duplex:-未知}，应为 ${speeds[i]} Mb/s 全双工"
        fi
        ready=0
    done
    (( ready || attempt == 25 )) && break
    sleep 0.2
done

restore_links
trap - EXIT
result=0
for i in "${!ports[@]}"; do
    name=${ports[i]}
    error=${errors[$name]:-${detail[$name]}}
    if [[ -n $error ]]; then
        echo "[FAIL] ${jacks[i]} / $name $error"
        result=1
    else
        echo "[PASS] ${jacks[i]} / $name ${speeds[i]} Mb/s 全双工"
    fi
done
exit "$result"
