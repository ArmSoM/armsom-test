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
        # Select one playback PCM per ALSA card. Capture-only cards cannot play.
        cards=$(LC_ALL=C aplay -l) || { echo "[FAIL] ALSA 播放设备枚举失败"; exit 1; }
        pcms=$(printf '%s\n' "$cards" | awk -F'[:, ]+' '/^card [0-9]+:/ {
            for (i=4; i<NF; i++) if ($i=="device" && !seen[$2]++) {print $2 "," $(i+1); break}
        }')
        [ -n "$pcms" ] || { echo "[FAIL] 未发现可播放的 ALSA 声卡"; exit 1; }
        result=0
        for pcm in $pcms; do
            card=$(cat "/proc/asound/card${pcm%,*}/id")
            echo "[INFO] 播放 $card (plughw:$pcm)，请试听"
            if ! timeout -k 2 12 aplay -D "plughw:$pcm" -d 5 /opt/armsomtest/audio.wav; then
                echo "[FAIL] $card (plughw:$pcm) 播放失败，请检查输出连接、占用和 ALSA 报错"
                result=1
            fi
        done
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
