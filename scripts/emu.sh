#!/bin/bash
# 模拟器走查小工具（需要先指定目标，避免误操作别的会话正在用的模拟器）：
#
#   HDC_TARGET=127.0.0.1:5565 scripts/emu.sh shot home          截图到 store-screenshots/dev/home.jpeg
#   HDC_TARGET=127.0.0.1:5565 scripts/emu.sh tap 660 1100       按像素坐标点按
#   HDC_TARGET=127.0.0.1:5565 scripts/emu.sh swipe 660 1600 660 800 [毫秒]
#   HDC_TARGET=127.0.0.1:5565 scripts/emu.sh text 你好           输入文字
#   HDC_TARGET=127.0.0.1:5565 scripts/emu.sh key Back            按键（Back / Home / Enter）
#   HDC_TARGET=127.0.0.1:5565 scripts/emu.sh logs [TAG ...]      只看本应用的关键日志
set -euo pipefail

TARGET="${HDC_TARGET:-}"
if [ -z "$TARGET" ]; then
  echo "用法: HDC_TARGET=<ip:port> scripts/emu.sh shot|tap|swipe|text|key|logs ..." >&2
  exit 2
fi
HDC="${HDC_BIN:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc}"
PROJ="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE=tech.zhongbei.cozyspace
REMOTE=/data/local/tmp/cozy_shot.jpeg

cmd="${1:-}"
shift || true
case "$cmd" in
  shot)
    NAME="${1:-shot}"
    mkdir -p "$PROJ/store-screenshots/dev"
    "$HDC" -t "$TARGET" shell snapshot_display -f "$REMOTE" >/dev/null
    "$HDC" -t "$TARGET" file recv "$REMOTE" "$PROJ/store-screenshots/dev/$NAME.jpeg" >/dev/null
    echo "$PROJ/store-screenshots/dev/$NAME.jpeg"
    ;;
  tap)
    "$HDC" -t "$TARGET" shell uitest uiInput click "$1" "$2" >/dev/null
    ;;
  swipe)
    "$HDC" -t "$TARGET" shell uitest uiInput swipe "$1" "$2" "$3" "$4" "${5:-300}" >/dev/null
    ;;
  text)
    "$HDC" -t "$TARGET" shell uitest uiInput inputText "$1" "$2" >/dev/null
    ;;
  key)
    "$HDC" -t "$TARGET" shell uitest uiInput keyEvent "${1:-Back}" >/dev/null
    ;;
  logs)
    # 只留应用自己的日志，去掉主题/图形库的噪声
    "$HDC" -t "$TARGET" shell hilog -x 2>/dev/null | grep " $BUNDLE/" | grep -Ev "AceTheme|2DGraphics|HistogramClient|PixelMap|CONCUR|PARAM_WATCHER"
    ;;
  *)
    echo "未知命令: $cmd" >&2
    exit 2
    ;;
esac
