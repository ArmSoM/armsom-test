#!/bin/bash

bt_pcba_test > /dev/null
sleep 5
hciconfig hci0 up > /dev/null || {
    rc=$?
    echo "[FAIL] 无法启用蓝牙控制器 hci0" >&2
    exit "$rc"
}
hciconfig -a | grep UP || {
    echo "[FAIL] 蓝牙控制器列表中未检测到 UP 状态" >&2
    exit 1
}
