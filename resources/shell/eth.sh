#!/bin/bash

# 1. 自动读取并获取 BOARD_ID
BOARD_ID=$(cat /proc/device-tree/compatible 2>/dev/null | tr '\0' '\n' | head -1 | cut -d ',' -f2 | cut -d '-' -f2-)


echo "=== 开始网口测试 ==="
echo "[INFO] 当前检测到的 BOARD_ID: [$BOARD_ID]"

# 2. 根据 BOARD_ID 动态配置网口参数（请按实际板卡需求修改）
case "$BOARD_ID" in
    "armsom-sige5")
        # DT aliases follow the two GMACs even when udev renames end0/end1.
        case "${1:-both}" in
            0|1) ports=$1 ;;
            both) ports="0 1" ;;
            *) echo "[FAIL] 无效的网口编号，请使用 0 或 1"; exit 1 ;;
        esac
        result=0
        for port in $ports; do
            alias=$(tr -d '\0' < "/proc/device-tree/aliases/ethernet$port") || exit 1
            iface=""
            for net in /sys/class/net/*; do
                [ -e "$net/device/of_node" ] || continue
                if [ "$net/device/of_node" -ef "/proc/device-tree$alias" ]; then
                    iface=${net##*/}; break
                fi
            done
            if [ -z "$iface" ]; then
                echo "[FAIL] ethernet$port ($alias) 没有注册网卡，请检查 GMAC 驱动"
                result=1
            elif [ "$(cat "/sys/class/net/$iface/carrier" 2>/dev/null)" != 1 ]; then
                echo "[FAIL] ethernet$port ($iface) 无链路，请检查网线、交换机和网卡 UP 状态"
                result=1
            else
                echo "[PASS] ethernet$port ($iface) 链路已连接，协商 $(cat "/sys/class/net/$iface/speed") Mbps"
            fi
        done
        exit "$result"
        ;;
    "armsom-sige7")
        case "${1:-both}" in
            0|1) ports=$1 ;;
            both) ports="0 1" ;;
            *) echo "[FAIL] 无效的网口编号，请使用 0 或 1"; exit 1 ;;
        esac
        result=0
        for port in $ports; do
            # Sige7 uses an RTL8125 on each of these two PCIe controllers.
            case "$port" in
                0) controller=fe170000.pcie ;;
                1) controller=fe190000.pcie ;;
            esac
            iface=""
            for net in /sys/devices/platform/"$controller"/pci*/*/*/net/*; do
                [ -d "$net" ] || continue
                iface=${net##*/}
                break
            done
            if [ -z "$iface" ]; then
                echo "[FAIL] ethernet$port ($controller) 没有注册网卡，请检查网卡驱动"
                result=1
            elif [ "$(cat "/sys/class/net/$iface/carrier" 2>/dev/null)" != 1 ]; then
                echo "[FAIL] ethernet$port ($iface) 无链路，请检查网线、交换机和网卡 UP 状态"
                result=1
            else
                echo "[PASS] ethernet$port ($iface) 链路已连接，协商 $(cat "/sys/class/net/$iface/speed") Mbps"
            fi
        done
        exit "$result"
        ;;
    "armsom-sige1")
        # GMAC1为千兆口，RTL8125为2.5G口；按驱动节点取实际网卡名。
        EXPECTED_SPEED=""
        case "${1:-1000}" in
            1000)
                NET_PATH="/sys/bus/platform/drivers/rk_gmac-dwmac/*/net/*"
                ;;
            2500)
                NET_PATH="/sys/bus/pci/drivers/r8169/*/net/*"
                ;;
            *) echo "[FAIL] 参数应为1000或2500"; exit 1 ;;
        esac
        IFACE=$(ls -d $NET_PATH 2>/dev/null | awk -F/ 'NR == 1 {print $NF}')
        ;;
    "armsom-aim7-io"|"armsom-cm5-io")
        IFACE="end0"
        EXPECTED_SPEED=1000
        TARGET_IP="192.168.10.1"
        ;;
    "armsom-w3")
        IFACE="eth0"
        EXPECTED_SPEED=1000
        TARGET_IP="192.168.10.1"
        ;;
    "armsom-p2pro")
        IFACE="end0"
        EXPECTED_SPEED=100   # 百兆网口示例
        TARGET_IP="192.168.10.1"
        ;;
    "sige6")
        IFACE="eth0"
        EXPECTED_SPEED=1000
        TARGET_IP="192.168.10.1"
        ;;
    "armsom-sige7s")
        IFACE="enP4p65s0"
        EXPECTED_SPEED=1000
        TARGET_IP="192.168.10.1"
        ;;
    "armsom-cm7s-io")
        IFACE="end1"
        EXPECTED_SPEED=1000
        TARGET_IP="192.168.10.1"
        ;;
    *)
        # 未匹配到具体型号时的默认策略
        IFACE="end0"
        EXPECTED_SPEED=1000
        TARGET_IP="192.168.10.1"
        echo "[WARN] 未知板卡类型 [$BOARD_ID]，使用默认配置 (网口: $IFACE)"
        ;;
esac

if [ -n "$EXPECTED_SPEED" ]; then
    echo "[INFO] 测试网口: $IFACE, 预期速率: ${EXPECTED_SPEED}Mbps, 目标网关: $TARGET_IP"
else
    echo "[INFO] 测试网口: $IFACE，要求链路已连接且有 IPv4 地址"
fi

# 3. 检测网卡节点是否存在
if [ -z "$IFACE" ] || [ ! -d "/sys/class/net/$IFACE" ]; then
    echo "[FAIL] 网卡 $IFACE 不存在"
    exit 1
fi

# 4. 检测物理网线连接状态 (Carrier)
CARRIER=$(cat /sys/class/net/$IFACE/carrier 2>/dev/null)
if [ "$CARRIER" != "1" ]; then
    echo "[FAIL] 网线未插入或链路处于 Down 状态"
    exit 2
fi
echo "[PASS] 物理网线连接正常"

# 5. 打印协商速率和双工模式
SPEED=$(cat /sys/class/net/$IFACE/speed 2>/dev/null)
DUPLEX=$(cat /sys/class/net/$IFACE/duplex 2>/dev/null)
echo "[INFO] 实际协商速率: ${SPEED} Mbps, 双工: ${DUPLEX}"

if [ -n "$EXPECTED_SPEED" ] && [ "$SPEED" -lt "$EXPECTED_SPEED" ]; then
    echo "[WARN] 网口速率异常 (实际: ${SPEED}M, 预期: ${EXPECTED_SPEED}M)"
fi

# 6. 检测 IPv4 地址获取情况
IP=$(ip -4 addr show $IFACE | grep -oP '(?<=inet\s)\d+(\.\d+){3}')
if [ -z "$IP" ]; then
    echo "[FAIL] 未获取到 IPv4 地址"
    exit 3
fi
echo "[PASS] 已获取 IP 地址: $IP"

echo "=== 板卡 [$BOARD_ID] 网口 [$IFACE] 测试完成：PASS ==="
exit 0
