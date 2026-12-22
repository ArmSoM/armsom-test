#!/bin/bash
# ETA-CORE3576 J16：只匹配 SD 卡，避免将板载 eMMC 当作 TF 卡。
DEV=
for block in /sys/class/block/mmcblk*; do
    [[ ${block##*/} =~ ^mmcblk[0-9]+$ ]] || continue
    [[ $(cat "$block/device/type" 2>/dev/null) == SD ]] || continue
    DEV="/dev/${block##*/}"
    break
done
if [[ ! -b "$DEV" ]]; then
    echo "[FAIL] J16 / TFCard 未找到 TF 卡，请检查插卡情况"
    exit 1
fi
if ! sectors=$(cat "$block/size") || [[ ! $sectors =~ ^[1-9][0-9]*$ ]] || (( sectors < 8192 )); then
    echo "[FAIL] J16 / TFCard 卡容量异常 $DEV"
    exit 1
fi
if ! timeout 10 dd if="$DEV" of=/dev/null bs=1M count=4 iflag=fullblock status=none; then
    echo "[FAIL] J16 / TFCard 读取 $DEV 前 4 MiB 失败或超时"
    exit 1
fi
echo "[PASS] J16 / TFCard $DEV 容量 $((sectors / 2048)) MiB，读取 4 MiB 成功"
