#!/bin/bash
# ETA-CORE3576 J15：只检查 NVMe 设备及容量，不挂载或写盘。
DEV=/dev/nvme0n1
if [[ ! -b "$DEV" ]]; then
    echo "[FAIL] J15 / M.2 未找到 NVMe 设备 $DEV"
    exit 1
fi

if ! bytes=$(timeout 5 blockdev --getsize64 "$DEV") || [[ ! $bytes =~ ^[1-9][0-9]*$ ]]; then
    echo "[FAIL] J15 / M.2 无法读取有效容量 $DEV"
    exit 1
fi
echo "[PASS] J15 / M.2 识别到 $DEV，容量 $((bytes / 1024 / 1024)) MiB"
# 记录实际协商链路，供工位排查降速问题。
pci=/sys/class/nvme/nvme0/device
if [[ -r $pci/current_link_speed && -r $pci/current_link_width ]]; then
    echo "[INFO] J15 / M.2 $(cat "$pci/current_link_speed") x$(cat "$pci/current_link_width")"
fi
