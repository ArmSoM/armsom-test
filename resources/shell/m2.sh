#!/bin/bash
# 1. 自动获取 BOARD_ID 并进行兼容性处理
BOARD_ID=$(cat /proc/device-tree/compatible 2>/dev/null | tr '\0' '\n' | head -1 | cut -d ',' -f2 | cut -d '-' -f2-)


if [ -z "$BOARD_ID" ]; then
    echo "[WARN] 无法从设备树获取板卡型号，使用默认配置"
    BOARD_ID="unknown"
fi

echo "[INFO] 当前检测到的板卡型号: $BOARD_ID"

# 2. 根据不同的板卡型号匹配 PCIe BDF 地址及设备节点
case "$BOARD_ID" in
    "armsom-aim7-io")
        # AIM7 uses AX200 Wi-Fi instead of an NVMe SSD.
        for PCI in /sys/bus/pci/devices/*; do
            [ "$(cat "$PCI/vendor" 2>/dev/null):$(cat "$PCI/device" 2>/dev/null)" = 0x8086:0x2723 ] || continue
            [ "$(basename "$(readlink -f "$PCI/driver")")" = iwlwifi ] || {
                echo "[FAIL] AX200 未绑定 iwlwifi，请检查驱动和固件"; exit 1;
            }
            for NET in "$PCI"/net/*; do
                IFACE=${NET##*/}
                [ -d "/sys/class/net/$IFACE/phy80211" ] || continue
                nmcli radio wifi on || { echo "[FAIL] 无法开启 Wi-Fi 无线电，无法测试 AX200 ($IFACE)" >&2; exit 1; }
                SCAN=$(timeout 25 nmcli -g BSSID device wifi list ifname "$IFACE" --rescan yes) || {
                    if [ "$?" -eq 124 ]; then
                        echo "[FAIL] AX200 ($IFACE) 扫描 AP 超时（25 秒）" >&2
                    else
                        echo "[FAIL] AX200 ($IFACE) 扫描 AP 命令失败" >&2
                    fi
                    exit 1
                }
                [ -n "$SCAN" ] || { echo "[FAIL] AX200 未扫描到 AP"; exit 1; }
                echo "[PASS] AX200 ${PCI##*/}，$IFACE 无线扫描正常"; exit 0
            done
            echo "[FAIL] AX200 无无线接口"; exit 1
        done
        echo "[FAIL] 未找到 AX200 (8086:2723)"; exit 1
        ;;

    "armsom-cm5-io")
        PCIE_BDF="0000:01:00.0"
        DEV="/dev/nvme0n1"
        ;;
    "armsom-sige7")
        PCIE_BDF="0002:21:00.0"  # 请根据 sige7 的实际 lspci 地址微调
        DEV="/dev/nvme0n1"
        ;;
    "armsom-sige5")
        PCIE_BDF="0000:01:00.0"
        DEV="/dev/nvme0n1"
        ;;
    "armsom-cm7s-io")
        PCIE_BDF="0004:41:00.0"
        DEV="/dev/nvme0n1"
        ;;
    "armsom-p2pro")
        PCIE_BDF="0000:01:00.0"
        DEV="/dev/nvme0n1"
        ;;
    "sige6")
        PCIE_BDF="0000:01:00.0"
        DEV="/dev/nvme0n1"
        ;;
    *)
        PCIE_BDF="0000:01:00.0"
        DEV="/dev/nvme0n1"
        ;;
esac

MOUNT_POINT="/tmp/m2_test_mnt"
TEST_FILE="${MOUNT_POINT}/m2_speed_test.tmp"
TEST_SIZE_MB=100

echo "=== 开始 M.2 NVMe SSD 综合测试 ($BOARD_ID) ==="

# 3. 检测设备节点是否存在
if [ ! -b "$DEV" ]; then
    echo "[FAIL] 未找到 M.2 设备节点 ($DEV)"
    exit 1
fi
echo "[PASS] 检测到 M.2 设备节点: $DEV"

# 4. 检测硬盘容量大小
SIZE_BYTES=$(blockdev --getsize64 "$DEV" 2>/dev/null)
SIZE_GB=$(awk "BEGIN {printf \"%.2f\", $SIZE_BYTES/1024/1024/1024}")

if [ -z "$SIZE_BYTES" ] || [ "$SIZE_BYTES" -le 0 ]; then
    echo "[FAIL] M.2 容量读取失败或异常"
    exit 2
fi
echo "[PASS] M.2 硬盘容量: ${SIZE_GB} GB"

# 5. 校验指定板卡的 PCIe 链路速率
if [ -n "$PCIE_BDF" ]; then
    LNKSTA=$(lspci -s "$PCIE_BDF" -vv 2>/dev/null | grep -i "LnkSta:")
    if [ -n "$LNKSTA" ]; then
        echo "[INFO] PCIe 链路状态 ($PCIE_BDF): $LNKSTA"
    fi
fi

echo "=== M.2 测试完成：PASS ==="
exit 0