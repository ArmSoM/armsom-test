#!/bin/bash

BOARD_ID=$(cat /proc/device-tree/compatible 2>/dev/null | tr '\0' '\n' | head -1 | cut -d ',' -f2 | cut -d '-' -f2-)
echo "[INFO] 当前识别出的板卡类型: ${BOARD_ID}"

read_probe_log() {
    if ! LOG=$(dmesg); then
        echo "[FAIL] 无法读取内核日志（dmesg），无法判断摄像头识别状态"
        exit 1
    fi
}

check_bound_sensor() {
    local label="$1 $2（I²C $4）"
    local device="/sys/bus/i2c/devices/$4"
    local driver
    if [ ! -d "$device" ]; then
        echo "[FAIL] $label 未找到对应的 I²C 设备"
    elif ! driver=$(readlink "$device/driver") || [ "${driver##*/}" != "$3" ]; then
        echo "[FAIL] $label 未绑定 $3 驱动"
    elif ! grep -qsE "(^|_)$3 $4$" /sys/class/video4linux/v4l-subdev*/name; then
        echo "[FAIL] $label 已绑定驱动，未找到 V4L2 传感器子设备"
    else
        echo "[PASS] $label 已注册"
        return 0
    fi
    return 1
}

check_cm7s_sensor() {
    local label="$1 $2（I²C $3）"
    if ! printf '%s\n' "$LOG" | grep -Fq "$4"; then
        echo "[FAIL] 未检测到 $label 摄像头，内核日志中无传感器识别成功记录"
    elif ! printf '%s\n' "$LOG" | grep -Fq "$5"; then
        echo "[FAIL] $label 已识别，内核日志中无对应的 D-PHY 匹配记录"
    else
        echo "[PASS] $label 传感器识别及 D-PHY 匹配成功"
        return 0
    fi
    return 1
}

case "$BOARD_ID" in
    "armsom-aim7-io")
        result=0
        check_bound_sensor CS0 IMX219 imx219 2-0010 || result=1
        check_bound_sensor CS1 IMX219 imx219 4-0010 || result=1
        check_bound_sensor CS2 OV13850 ov13850 3-0010 || result=1
        check_bound_sensor CS3 OV13850 ov13850 6-0010 || result=1
        exit "$result"
        ;;

    "armsom-sige5")
        result=0
        check_bound_sensor J25 OV13850 ov13850 4-0010 || result=1
        check_bound_sensor J12 OV13850 ov13850 5-0010 || result=1
        if [ "$result" -ne 0 ]; then
            dmesg | grep -E 'ov13850 (4|5)-0010: (Detected|Unexpected sensor id)' | tail -6
            echo "[FAIL] 需要两颗 OV13850，请按接口检查模组、排线和供电"
        fi
        exit "$result"
        ;;
    "armsom-sige7")
        result=0
        check_bound_sensor J12 OV13850 ov13850 3-0010 || result=1
        check_bound_sensor J25 OV13850 ov13850 4-0010 || result=1
        if [ "$result" -ne 0 ]; then
            echo "[FAIL] 请检查 J12、J25 的 OV13850 模组、排线和对应的摄像头 overlay"
        fi
        exit "$result"
        ;;

    "armsom-cm5-io")
        # This board passes if either supported sensor is detected.
        read_probe_log
        if printf '%s\n' "$LOG" | grep -i 'imx219' | grep -Eiq 'Detected IMX000219 sensor|: (imx219 )?probe success|: (imx219 )?sensor found|: found (an? )?imx219'; then
            echo "[PASS] 检测到 IMX219 摄像头"
            exit 0
        fi
        if printf '%s\n' "$LOG" | grep '13850' | grep -Fq 'Detected OV00d850 sensor, REVISION 0xb2'; then
            echo "[PASS] 检测到 OV13850 摄像头"
            exit 0
        fi
        echo "[FAIL] 未检测到 IMX219 摄像头，内核日志中无识别成功记录"
        if printf '%s\n' "$LOG" | grep '13850' | grep -Fq 'Detected OV00d850 sensor'; then
            echo "[FAIL] OV13850 已识别，内核日志中无产测要求的 REVISION 0xb2 记录"
        else
            echo "[FAIL] 未检测到 OV13850 摄像头，内核日志中无识别成功记录"
        fi
        exit 1
        ;;

    "armsom-sige7s")
        read_probe_log
        if printf '%s\n' "$LOG" | grep -Fq "Detected IMX000219 sensor"; then
            echo "[PASS] 检测到 IMX219 摄像头"
            exit 0
        fi
        echo "[FAIL] 未检测到 IMX219 摄像头，内核日志中无识别成功记录"
        exit 1
        ;;

    "armsom-cm7s-io")
        read_probe_log
        result=0
        check_cm7s_sensor CS0 IMX219 4-0010 'imx219 4-0010: Detected IMX000219 sensor' \
            'rockchip-csi2-dphy csi2-dcphy0: dphy0 matches m01_b_imx219 4-0010:bus type 5' || result=1
        check_cm7s_sensor CS1 OV13850 1-0010 'ov13850 1-0010: Detected OV00d850 sensor' \
            'rockchip-csi2-dphy csi2-dphy0: dphy0 matches m00_b_ov13850 1-0010:bus type 5' || result=1
        exit "$result"
        ;;

    "sige6" | "armsom-sige6")
        echo "检测到全志 Sige6 板卡，使用专用测试程序检测摄像头..."

        if ! command -v csi_test_mplane >/dev/null; then
            echo "[FAIL] csi_test_mplane 命令未找到，请确认程序路径"
            exit 1
        fi

        # 获取传感器列表
        if ! MEDIA_OUTPUT=$(media-ctl -d /dev/media0 -p) || [ -z "$MEDIA_OUTPUT" ]; then
            echo "[FAIL] media-ctl 无法读取 /dev/media0 的拓扑信息"
            exit 1
        fi

        HAS_IMX219=$(echo "$MEDIA_OUTPUT" | grep -q "imx219" && echo "yes" || echo "no")
        HAS_OV13850=$(echo "$MEDIA_OUTPUT" | grep -q "ov13850_mipi" && echo "yes" || echo "no")

        # 如果两个传感器都未检测到，直接失败
        if [ "$HAS_IMX219" = "no" ] && [ "$HAS_OV13850" = "no" ]; then
            echo "[FAIL] 未检测到 IMX219 摄像头，/dev/media0 拓扑中无对应传感器"
            echo "[FAIL] 未检测到 OV13850 摄像头，/dev/media0 拓扑中无对应传感器"
            exit 1
        fi

        # 测试函数：尝试抓图，检查文件是否生成，失败后重试一次
        test_camera() {
            local dev=$1
            local w=$2
            local h=$3
            local mode=$4
            local tmp_dir="/tmp"

            rm -f ${tmp_dir}/fb${dev}_y${mode}_*.bin

            # 第一次尝试
            csi_test_mplane $dev 0 $w $h $tmp_dir $mode 5 >/dev/null 2>&1
            if ls ${tmp_dir}/fb${dev}_y${mode}_*.bin 1>/dev/null 2>&1; then
                rm -f ${tmp_dir}/fb${dev}_y${mode}_*.bin
                return 0
            fi

            # 重试一次
            sleep 1
            csi_test_mplane $dev 0 $w $h $tmp_dir $mode 5 >/dev/null 2>&1
            if ls ${tmp_dir}/fb${dev}_y${mode}_*.bin 1>/dev/null 2>&1; then
                rm -f ${tmp_dir}/fb${dev}_y${mode}_*.bin
                return 0
            fi

            return 1
        }

        SUCCESS_COUNT=0

        # 测试 IMX219（video0）
        if [ "$HAS_IMX219" = "yes" ]; then
            echo "检测到 IMX219，测试 /dev/video0 (1920x1080)..."
            if test_camera 0 1920 1080 5; then
                echo "[PASS] IMX219 抓图成功"
                SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
            else
                echo "[FAIL] IMX219（/dev/video0，1920×1080）连续两次抓图均未生成帧文件"
            fi
        else
            echo "[WARN] 未检测到 IMX219 传感器，跳过"
        fi

        # 测试 OV13850（video8）
        if [ "$HAS_OV13850" = "yes" ]; then
            echo "检测到 OV13850，测试 /dev/video8 (2112x1568)..."
            if test_camera 8 2112 1568 5; then
                echo "[PASS] OV13850 抓图成功"
                SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
            else
                echo "[FAIL] OV13850（/dev/video8，2112×1568）连续两次抓图均未生成帧文件"
            fi
        else
            echo "[WARN] 未检测到 OV13850 传感器，跳过"
        fi

        # 判断：是否所有检测到的传感器都成功？
        # 根据您的要求：两个摄像头都接上，所以期望成功数为2（如果两个都检测到）
        EXPECTED_COUNT=0
        [ "$HAS_IMX219" = "yes" ] && EXPECTED_COUNT=$((EXPECTED_COUNT + 1))
        [ "$HAS_OV13850" = "yes" ] && EXPECTED_COUNT=$((EXPECTED_COUNT + 1))

        if [ "$SUCCESS_COUNT" -eq "$EXPECTED_COUNT" ] && [ "$EXPECTED_COUNT" -gt 0 ]; then
            echo "[PASS] 所有已检测到的摄像头均抓图成功！"
            exit 0
        else
            exit 1
        fi
        ;;

    *)
        echo "[FAIL] 未适配的板卡类型（${BOARD_ID:-无法读取设备树板型}），无法执行摄像头测试"
        exit 1
        ;;
esac
