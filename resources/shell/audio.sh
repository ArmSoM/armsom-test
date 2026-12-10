#!/bin/bash

BOARD_ID=$(cat /proc/device-tree/compatible | tr '\0' '\n' | head -1 | cut -d ',' -f2 | cut -d '-' -f2-)


case "$BOARD_ID" in
    "armsom-sige1")
        TEST_WAV="/opt/armsomtest/audio.wav"
        echo "[INFO] 耳机和 HDMI 同时播放测试音，请分别确认声音"
        aplay -D plughw:CARD=rockchiphdmi,DEV=0 "$TEST_WAV" &
        HDMI_PID=$!

        RESULT=0
        if ! { amixer -c rk3528acodec sset 'DAC LEFT LINEOUT' 70% &&
               amixer -c rk3528acodec sset 'DAC RIGHT LINEOUT' 70% &&
               aplay -D plughw:CARD=rk3528acodec,DEV=0 "$TEST_WAV"; }; then
            echo "[FAIL] 耳机音量设置或播放失败" >&2
            RESULT=1
        fi
        if ! wait "$HDMI_PID"; then
            echo "[FAIL] HDMI 播放失败" >&2
            RESULT=1
        fi
        exit "$RESULT"
        ;;
    "armsom-aim7-io")
        echo "[INFO] HDMI 播放 8 秒，请人工确认声音"
        aplay -D plughw:CARD=rockchiphdmi0,DEV=0 -d 8 /opt/armsomtest/audio.wav || exit 1
        echo "[INFO] 播放结束，请点击通过确认实际声音"
        exit 0
        ;;

    "armsom-cm5-io")
        echo "检测到 ArmSom CM5 IO 板，准备同时测试 Codec/DP/HDMI..."
        # 3. 后面继续放你原来的三个设备同时播放逻辑
        TEST_WAV="/opt/armsomtest/audio.wav"

        aplay -D plughw:0,0 "$TEST_WAV" >/dev/null 2>&1 & PID_CARD0=$!
        aplay -D plughw:1,0 "$TEST_WAV" >/dev/null 2>&1 & PID_CARD1=$!
        aplay -D plughw:2,0 "$TEST_WAV" >/dev/null 2>&1 & PID_CARD2=$!
        wait $PID_CARD0 $PID_CARD1 $PID_CARD2
        
        echo "三个设备同时播放完成！"
        exit 0
        ;;
    "armsom-sige7s")
        # 先耳机、再DP和HDMI，每个声卡播放8秒。
        RESULT=0
        for CARD in rockchipes8316c rockchipdp0 rockchiphdmi0; do
            echo "[INFO] 正在播放 $CARD，请人工检查声音"
            if ! aplay -D "plughw:CARD=$CARD,DEV=0" -d 8 /opt/armsomtest/audio.wav; then
                echo "[FAIL] $CARD 播放失败"
                RESULT=1
            fi
        done
        echo "音频播放完成，请人工确认耳机、DP、HDMI的声音！"
        exit "$RESULT"
        ;;
    "armsom-sige5")
        test_wav=/opt/armsomtest/audio.wav

        sige5_play() {
            echo "[INFO] 播放 $1，请试听"
            if timeout -k 1 8 aplay -N -D "plughw:CARD=$2,DEV=0" -d 5 "$test_wav"; then
                return 0
            fi
            echo "[FAIL] $1 播放失败，请检查连接和 ALSA 报错" >&2
            return 1
        }

        sige5_headphones() (
            codec=rockchipes8388c
            saved_controls=
            restore_controls() {
                restore_ok=0
                while IFS='|' read -r name value; do
                    [ -n "$name" ] || continue
                    amixer -q -c "$codec" cset "name=$name" "$value" || restore_ok=1
                done <<EOF
$saved_controls
EOF
                if [ "$restore_ok" -ne 0 ]; then
                    echo '[FAIL] 恢复耳机混音器状态失败' >&2
                fi
                return "$restore_ok"
            }
            trap 'rc=$?; restore_controls || rc=1; exit "$rc"' EXIT
            trap 'exit 1' HUP INT TERM

            # The Sige5 headphone header uses OUT1 in the SDK's ES8388 profile.
            while IFS='|' read -r name value; do
                old=$(amixer -c "$codec" cget "name=$name" | sed -n 's/^[[:space:]]*: values=//p')
                if [ -z "$old" ]; then
                    echo "[FAIL] 无法读取耳机混音控件 $name" >&2
                    exit 1
                fi
                saved_controls="$name|$old
$saved_controls"
                if ! amixer -q -c "$codec" cset "name=$name" "$value"; then
                    echo "[FAIL] 无法设置耳机混音控件 $name" >&2
                    exit 1
                fi
            done <<'CONTROLS'
PCM Volume|152,152
Output 1 Playback Volume|30,30
Left Mixer Left Playback Switch|on
Right Mixer Right Playback Switch|on
OUT1 Switch|on
CONTROLS
            sige5_play 耳机 "$codec"
        )

        result=0
        sige5_play HDMI rockchiphdmi || result=1
        sige5_headphones || result=1

        # The DP card can enumerate even with no cable plugged in.
        dp_link=unknown
        for status in /sys/class/drm/card*-DP-*/status; do
            [ -r "$status" ] || continue
            read -r dp_link < "$status" || continue
            [ "$dp_link" = disconnected ] || break
        done
        if [ "$dp_link" = disconnected ]; then
            echo '[INFO] DP 未连接，本轮跳过 DP 播放'
        else
            sige5_play DP rockchipdp0 || result=1
        fi
        exit "$result"
        ;;
    "armsom-sige7")
        echo "检测到 Sige 系列板卡，执行适配逻辑..."
        aplay -D hw:2,0 /opt/armsomtest/audio.wav
        exit 0
        ;;
    "armsom-cm7s-io")
        echo "检测到 ArmSoM CM7S IO 板，准备同时测试 DP/HDMI/ES8388..."

        TEST_WAV="/opt/armsomtest/audio.wav"

        # 播放前配置 ES8388
        amixer -c 2 cset numid=34 15,15
        amixer -c 2 cset numid=55 on

        # 三个声卡同时播放
        aplay -D hw:0,0 "$TEST_WAV" >/dev/null 2>&1 & PID_CARD0=$!
        aplay -D hw:1,0 "$TEST_WAV" >/dev/null 2>&1 & PID_CARD1=$!
        aplay -D hw:2,0 "$TEST_WAV" >/dev/null 2>&1 & PID_CARD2=$!

        # 等待三个播放进程结束
        wait $PID_CARD0 $PID_CARD1 $PID_CARD2

        echo "三个声卡同时播放完成，请人工检查声音是否正常！"
        exit 0
        ;;
    "sige6")
        echo "检测到 ArmSom Sige6 板，开始播放音频..."
        TEST_WAV="/opt/armsomtest/audio.wav"
        aplay -D hw:0,0 "$TEST_WAV"
        echo "音频播放完成！"
        exit 0
        ;;
    *)
        echo "未知的板卡类型: $BOARD_ID，终止测试！"
        exit 1
        ;;
esac
