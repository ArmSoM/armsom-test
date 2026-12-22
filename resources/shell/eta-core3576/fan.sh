#!/bin/bash
# J2 风扇试转。正常结束和中断都要求停转，之后仍由内核温控接管。
fail() {
    echo "[FAIL] J2 / FAN $1"
    exit 1
}

grep -zFxq 'eta,core3576' /proc/device-tree/compatible || fail "板型不匹配"
set -- /sys/devices/platform/pwm-fan/hwmon/hwmon*/pwm1
if [[ $# != 1 || ! -w $1 ]]; then
    fail "未找到唯一可写的风扇 PWM 节点"
fi
pwm=$1
exec 9>/run/lock/armsom-fan-test.lock || fail "无法创建测试锁"
flock -n 9 || fail "风扇测试正在运行"

stop_fan() {
    local rc=$?
    if ! printf '0\n' > "$pwm"; then
        echo "[FAIL] J2 / FAN 停转指令写入失败"
        rc=1
    fi
    exit "$rc"
}
trap stop_fan EXIT
trap 'exit 1' HUP INT TERM

echo "[INFO] J2 / FAN 试转 10 秒，请观察风扇"
printf '254\n' > "$pwm" || fail "无法启动风扇"
end=$(awk '{print int($1 * 100) + 1000}' /proc/uptime) || fail "读取时钟失败"
while :; do
    now=$(awk '{print int($1 * 100)}' /proc/uptime) || fail "读取时钟失败"
    (( now < end )) || break
    read -r duty < "$pwm" || fail "无法读取 PWM"
    if [[ $duty != 254 ]]; then
        printf '254\n' > "$pwm" || fail "无法维持试转"
    fi
    sleep 0.1
done
echo "[INFO] J2 / FAN 试转结束，请人工确认转动和停转"
