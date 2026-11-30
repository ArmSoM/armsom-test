#!/bin/bash

for state in down up; do
    ifconfig wlan0 "$state" > /dev/null || {
        rc=$?
        echo "[FAIL] Wi-Fi 接口 wlan0 切换到 $state 失败" >&2
        exit "$rc"
    }
done
ifconfig wlan0 | grep UP || {
    echo "[FAIL] 未检测到 wlan0 的 UP 状态" >&2
    exit 1
}
