#!/bin/bash

# 1. 统一解析 BOARD_ID
BOARD_ID=$(cat /proc/device-tree/compatible 2>/dev/null | tr '\0' '\n' | head -1 | cut -d ',' -f2 | cut -d '-' -f2-)


# 2. 根据不同板卡设置需求
case "$BOARD_ID" in
    "armsom-sige1"|"armsom-sige5")
        REQ_USB2_3_COUNT=1 # 一个USB2.0 U盘
        REQ_USB3_COUNT=0
        REQ_USB1_COUNT=1   # 一个USB1.x鼠标（1.5/12Mbps）
        ;;
    "armsom-aim7-io")
        REQ_USB2_3_COUNT=2
        REQ_USB3_COUNT=0
        REQ_USB1_COUNT=2
        ;;

    "armsom-cm5-io")
        REQ_USB2_3_COUNT=2 # 要求 USB2.0 + USB3.0 设备总数达到 2 个
        REQ_USB3_COUNT=0
        REQ_USB1_COUNT=2   # 要求 2 个 USB 1.x 键鼠设备 (1.5Mbps / 12Mbps)
        ;;
    "sige5")
        REQ_USB2_3_COUNT=0
        REQ_USB3_COUNT=1
        REQ_USB1_COUNT=0
        ;;
    "sige6")
        REQ_USB2_3_COUNT=2  # 要求 USB2.0 + USB3.0 设备总数达到 2 个
        REQ_USB3_COUNT=0
        REQ_USB1_COUNT=2   # 要求 2 个 USB 1.x 键鼠设备 (1.5Mbps / 12Mbps)
        ;;
    "armsom-sige7s")
        REQ_USB2_3_COUNT=2 # 要求 USB2.0 + USB3.0 设备总数达到 2 个
        REQ_USB3_COUNT=0
        REQ_USB1_COUNT=2   # 要求 2 个 USB 1.x 键鼠设备 (1.5Mbps / 12Mbps)
        ;;
    "armsom-cm7s-io")
        REQ_USB2_3_COUNT=2 # 要求 USB2.0 + USB3.0 设备总数达到 2 个
        REQ_USB3_COUNT=0
        REQ_USB1_COUNT=2   # 要求 2 个 USB 1.x 键鼠设备 (1.5Mbps / 12Mbps)
        ;;
    "w3" | "sige7" | *)
        REQ_USB2_3_COUNT=0
        REQ_USB3_COUNT=2
        REQ_USB1_COUNT=0
        ;;
esac

if [ "$BOARD_ID" = "armsom-sige5" ] || [ "$BOARD_ID" = "armsom-sige1" ] || [ "$BOARD_ID" = "armsom-aim7-io" ] || [ "$BOARD_ID" = "armsom-cm5-io" ] || [ "$BOARD_ID" = "armsom-sige7s" ] || [ "$BOARD_ID" = "sige6" ] || [ "$BOARD_ID" = "armsom-cm7s-io" ]; then
    echo "[INFO] 当前板卡: $BOARD_ID | 目标需求 -> (USB3.0+USB2.0): ${REQ_USB2_3_COUNT}个, USB1.x(键鼠): ${REQ_USB1_COUNT}个"
else
    echo "[INFO] 当前板卡: $BOARD_ID | 目标需求 -> USB3.0: ${REQ_USB3_COUNT}个, USB1.x(键鼠): ${REQ_USB1_COUNT}个"
fi
echo "------------------------------------------------------------------"

ACTUAL_USB3_COUNT=0
ACTUAL_USB2_COUNT=0
ACTUAL_USB1_COUNT=0
AIM7_HID_COUNT=0

for dev_dir in /sys/bus/usb/devices/*; do
    # 过滤 1: 忽略接口节点（路径带冒号，如 1-1:1.0，使用 case 语法兼容 dash/sh）
    case "$dev_dir" in
        *:*) continue ;;
    esac

    # 过滤 2: 必须包含 speed 节点
    [ -f "$dev_dir/speed" ] || continue

    # 过滤 3: 根据 bDeviceClass 过滤 Hub 节点 (09 表示 USB Hub)
    DEV_CLASS=""
    [ -f "$dev_dir/bDeviceClass" ] && DEV_CLASS=$(cat "$dev_dir/bDeviceClass" 2>/dev/null)
    if [ "$DEV_CLASS" = "09" ] || [ "$DEV_CLASS" = "0x09" ]; then
        continue
    fi

    # 提取设备信息
    # AIM7: exclude internal Bluetooth; count each physical keyboard/mouse once.
    if [ "$BOARD_ID" = "armsom-aim7-io" ]; then
        [ "$(cat "$dev_dir/idVendor"):$(cat "$dev_dir/idProduct")" != 8087:0029 ] || continue
        HID=0
        for INTF in "$dev_dir":*; do
            [ -f "$INTF/bInterfaceClass" ] || continue
            [ "$(cat "$INTF/bInterfaceClass")" = 03 ] || continue
            case "$(cat "$INTF/bInterfaceProtocol")" in 01|02) HID=1 ;; esac
        done
        AIM7_HID_COUNT=$((AIM7_HID_COUNT + HID))
    fi
    SPEED=$(cat "$dev_dir/speed" 2>/dev/null)
    DEV_NAME=$(cat "$dev_dir/product" 2>/dev/null || echo "Unknown Device")
    DEV_PATH=$(basename "$dev_dir")

    # 匹配速率
    if [ "$SPEED" = "5000" ] || [ "$SPEED" = "10000" ]; then
        ACTUAL_USB3_COUNT=$((ACTUAL_USB3_COUNT + 1))
        echo "[FIND USB3.0/3.1] 路径: $DEV_PATH | 速率: ${SPEED}M | 名称: $DEV_NAME"
    elif [ "$SPEED" = "480" ]; then
        ACTUAL_USB2_COUNT=$((ACTUAL_USB2_COUNT + 1))
        echo "[FIND USB2.0]     路径: $DEV_PATH | 速率: ${SPEED}M | 名称: $DEV_NAME"
    elif [ "$SPEED" = "1.5" ] || [ "$SPEED" = "12" ]; then
        if [ "$BOARD_ID" = armsom-sige5 ]; then
            # A low/full-speed hub, audio adapter or arbitrary HID is not a keyboard/mouse.
            keyboard_mouse=0
            for intf in "$dev_dir":*; do
                [ "$(cat "$intf/bInterfaceClass" 2>/dev/null)" = 03 ] || continue
                case "$(cat "$intf/bInterfaceProtocol" 2>/dev/null)" in
                    01|02) keyboard_mouse=1; break ;;
                esac
                for event in "$intf"/*/input/input*/event*; do
                    [ -e "$event" ] || continue
                    if udevadm info -q property -p "$(readlink -f "$event")" |
                            grep -Eq '^ID_INPUT_(KEYBOARD|MOUSE)=1$'; then
                        keyboard_mouse=1; break
                    fi
                done
            done
            [ "$keyboard_mouse" -eq 1 ] || continue
        fi
        ACTUAL_USB1_COUNT=$((ACTUAL_USB1_COUNT + 1))
        echo "[FIND USB1.x]     路径: $DEV_PATH | 速率: ${SPEED}M | 名称: $DEV_NAME"
    fi
done

echo "------------------------------------------------------------------"
[ "$BOARD_ID" != "armsom-aim7-io" ] || ACTUAL_USB1_COUNT=$AIM7_HID_COUNT
ACTUAL_USB2_3_TOTAL=$((ACTUAL_USB3_COUNT + ACTUAL_USB2_COUNT))
echo "[INFO] 统计结果 -> USB3.0/3.1: ${ACTUAL_USB3_COUNT}个, USB2.0: ${ACTUAL_USB2_COUNT}个 (合计: ${ACTUAL_USB2_3_TOTAL}个), USB1.x: ${ACTUAL_USB1_COUNT}个"

PASS=true

if [ "$BOARD_ID" = "armsom-sige5" ] || [ "$BOARD_ID" = "armsom-sige1" ] || [ "$BOARD_ID" = "armsom-aim7-io" ] || [ "$BOARD_ID" = "armsom-cm5-io" ] || [ "$BOARD_ID" = "armsom-sige7s" ] || [ "$BOARD_ID" = "sige6" ] || [ "$BOARD_ID" = "armsom-cm7s-io" ]; then
    # 判断 USB2.0 + USB3.0 总数是否达标
    if [ "$ACTUAL_USB2_3_TOTAL" -lt "$REQ_USB2_3_COUNT" ]; then
        echo "[FAIL] USB 2.0 + 3.0 接口识别未达标 (需要至少 $REQ_USB2_3_COUNT 个，实际识别到 $ACTUAL_USB2_3_TOTAL 个)"
        PASS=false
    fi
else
    # 其它板卡沿用原逻辑（严格判断 USB 3.0 数量）
    if [ "$ACTUAL_USB3_COUNT" -lt "$REQ_USB3_COUNT" ]; then
        echo "[FAIL] USB 3.0 接口识别未达标 (需要 $REQ_USB3_COUNT 个，实际识别到 $ACTUAL_USB3_COUNT 个)"
        PASS=false
    fi
fi

# 判断 USB 1.x (键鼠) 数量
if [ "$ACTUAL_USB1_COUNT" -lt "$REQ_USB1_COUNT" ]; then
    echo "[FAIL] USB 1.x (键鼠) 接口识别未达标 (需要 $REQ_USB1_COUNT 个，实际识别到 $ACTUAL_USB1_COUNT 个)"
    PASS=false
fi

if [ "$PASS" = true ]; then
    echo "[PASS] USB 接口综合测试通过"
    exit 0
else
    exit 1
fi
