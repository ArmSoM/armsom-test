#!/bin/bash
# ETA-CORE3576：每个插座单独短接 2、3 脚（TX、RX）。

UART_DIR="${ETA_UART_DIR:-/dev}"

check_uart() (
    export LC_ALL=C
    name=$1
    dev=$2
    saved=
    error=

    finish() {
        local rc=$?
        if [[ -n $saved ]] && ! timeout 1 stty "$saved" <&9 2>/dev/null &&
           [[ $(stty -g <&9 2>/dev/null) != "$saved" ]]; then
            error="${error:+$error，}恢复串口设置失败"
            rc=1
        fi
        if (( rc )); then
            echo "[FAIL] $name ($dev) ${error:-测试中断}"
        else
            echo "[PASS] $name ($dev) 短接收发正常"
        fi
        exit "$rc"
    }
    fail() { error=$1; exit 1; }
    trap finish EXIT
    trap 'exit 1' HUP INT TERM

    [[ -c $dev ]] || fail "串口设备不存在"
    { exec 9<>"$dev"; } 2>/dev/null || fail "无法打开串口，请检查权限"
    flock -n 9 || fail "无法锁定串口，请检查是否被占用"
    saved=$(stty -g <&9 2>/dev/null) || fail "无法读取串口设置"
    timeout 1 stty raw -echo 115200 cs8 -parenb -cstopb clocal cread -crtscts -ixon -ixoff min 1 time 0 <&9 2>/dev/null ||
        fail "设置 115200 8N1 失败"

    # 限时清除旧数据，每次发送不同的 16 字节 ASCII 帧。
    if IFS= read -r -N 256 -t 0.03 _ <&9; then
        fail "接收端持续有数据，请检查外接设备"
    fi
    printf -v frame '%04X%04X%04X%04X' "$RANDOM" "$RANDOM" "$RANDOM" "$RANDOM"
    printf '%s' "$frame" >&9 || fail "发送失败"
    IFS= read -r -N "${#frame}" -t 1 data <&9 ||
        fail "接收超时或中断（${#data}/${#frame} 字节），请检查 2、3 脚短接"
    [[ $data == "$frame" ]] || fail "回读不一致，请检查接线和信号质量"
)

result=0
check_uart "CN3 / UART6"  "$UART_DIR/ttyS6"  || result=1
check_uart "CN4 / UART7"  "$UART_DIR/ttyS7"  || result=1
check_uart "CN5 / UART10" "$UART_DIR/ttyS10" || result=1
exit "$result"
