#!/bin/bash
# ETA-CORE3576：J13 检测 U 盘，J14 检测键盘或鼠标。

USB_DIR="${ETA_USB_DIR:-/sys/bus/usb/devices}"
UDEV_DIR="${ETA_UDEV_DIR:-/run/udev/data}"
shopt -s nullglob

is_keyboard_mouse() {
    local intf=$1 event number
    case "$(cat "$intf/bInterfaceProtocol" 2>/dev/null)" in
        01|02) return 0 ;;
    esac
    # 非启动协议 HID 通过本接口下的输入事件判断，排除其它 HID 设备。
    for event in "$intf"/*/input/input*/event*/dev; do
        read -r number < "$event" || continue
        grep -Eq '^E:ID_INPUT_(KEYBOARD|MOUSE)=1$' "$UDEV_DIR/c$number" 2>/dev/null && return 0
    done
    return 1
}

disk=""
hid=""
for dev in "$USB_DIR"/*-*; do
    name=${dev##*/}
    [[ $name != *:* ]] || continue
    # 总线编号动态分配。只测 USB-A 主控，排除 23000000.usb 上的 Type-C 设备。
    [[ $(readlink -f "$dev") == */23400000.usb/* ]] || continue
    route=$(cat "$dev/devpath" 2>/dev/null)
    speed=$(cat "$dev/speed" 2>/dev/null)
    for intf in "$dev/$name":*; do
        class=$(cat "$intf/bInterfaceClass" 2>/dev/null)
        # J13 的 USB3 直连主控，USB2 经板载 HUB 端口 1；J14 走端口 2。
        if [[ $class == 08 ]]; then
            if [[ $route =~ ^[0-9]+$ && $speed =~ ^(5000|10000)$ ]] ||
               [[ $route =~ ^[0-9]+\.1$ && $speed == 480 ]]; then
                disk="$name $speed Mb/s"
            fi
        elif [[ $class == 03 && $route =~ ^[0-9]+\.2$ ]] && is_keyboard_mouse "$intf"; then
            hid=$name
        fi
    done
done

result=0
if [[ -n $disk ]]; then
    echo "[PASS] J13 / USB-A U盘 $disk"
else
    echo "[FAIL] J13 / USB-A 未识别 USB 2.0/3.x U盘"
    result=1
fi
if [[ -n $hid ]]; then
    echo "[PASS] J14 / USB-A 键鼠 $hid"
else
    echo "[FAIL] J14 / USB-A 未识别键盘或鼠标"
    result=1
fi
exit "$result"
