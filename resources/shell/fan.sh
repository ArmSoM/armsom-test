#!/bin/sh

BOARD_ID=$(tr '\0' '\n' </proc/device-tree/compatible | head -n 1 | cut -d ',' -f2 | cut -d '-' -f2-)
case "$BOARD_ID" in
    armsom-sige5|armsom-sige7)
        set -- /sys/devices/platform/pwm-fan/hwmon/hwmon*/pwm1
        # 254 is close to full speed and distinct from the thermal cooling levels.
        TEST_PWM=254
        ;;
    *) echo "[FAIL] $BOARD_ID 暂无 FAN 测试配置"; exit 1 ;;
esac

[ "$#" -eq 1 ] && [ -w "$1" ] || { echo '[FAIL] 未找到可写的风扇 PWM 节点'; exit 1; }
PWM=$1
exec 9>/run/lock/armsom-fan-test.lock
flock -n 9 || { echo '[FAIL] FAN 测试正在运行'; exit 1; }
OLD_PWM=$(cat "$PWM") || exit 1

restore_pwm() {
    current=$(cat "$PWM") || return 1
    [ "$current" != "$TEST_PWM" ] || printf '%s\n' "$OLD_PWM" > "$PWM"
}
trap 'rc=$?; restore_pwm || rc=1; exit "$rc"' 0
trap 'exit 1' HUP INT TERM

echo '[INFO] FAN 试转 10 秒，请观察风扇'
printf '%s\n' "$TEST_PWM" > "$PWM" || exit 1
END_TIME=$(awk '{ print int($1 * 100) + 1000 }' /proc/uptime)
while [ "$(awk '{ print int($1 * 100) }' /proc/uptime)" -lt "$END_TIME" ]; do
    CURRENT_PWM=$(cat "$PWM") || exit 1
    if [ "$CURRENT_PWM" != "$TEST_PWM" ]; then
        # The thermal driver may request a different duty during the test.
        OLD_PWM=$CURRENT_PWM
        printf '%s\n' "$TEST_PWM" > "$PWM" || exit 1
    fi
    sleep 0.1
done
echo '[INFO] FAN 试转结束，请人工确认实际转停'
