#!/usr/bin/env bash
# seed.sh —— 休眠种子：打包 / 唤醒 / 心跳（POSIX 通用版）
#
# 用法：
#   bash seed.sh pack      --source <助手目录> --out <种子目录> [--password <密码>]
#   bash seed.sh wake      --seed <种子.7z> --target <恢复目录> [--password <密码>]
#   bash seed.sh heartbeat --out <种子目录>
#
# 密码可以从环境变量 SEED_PASSWORD 取，不会被写进任何文件。

set -eu

CMD="${1:-pack}"
if [ $# -gt 0 ]; then shift; fi
SOURCE=""; OUT="."; SEED=""; TARGET=""; PASSWORD="${SEED_PASSWORD:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --source) SOURCE="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --seed) SEED="$2"; shift 2 ;;
    --target) TARGET="$2"; shift 2 ;;
    --password) PASSWORD="$2"; shift 2 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

SEVENZIP="$(command -v 7z || command -v 7za || true)"

heartbeat() {
  local dir="$1"
  mkdir -p "$dir"
  local now epoch host
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  epoch="$(date +%s)"
  host="$(hostname)"
  cat > "$dir/心跳.json" <<JSON
{
  "at": "$now",
  "epoch": $epoch,
  "machine": "$host",
  "note": "本地还活着。这个文件超过阈值没更新，云端就可以认为本地不在了。"
}
JSON
  echo "心跳已更新：$dir/心跳.json"
}

case "$CMD" in
  pack)
    [ -n "$SOURCE" ] && [ -d "$SOURCE" ] || { echo "pack: 要给 --source（目录）" >&2; exit 2; }
    [ "${#PASSWORD}" -ge 8 ] || { echo "pack: 密码至少 8 位" >&2; exit 2; }
    [ -n "$SEVENZIP" ] || { echo "pack: 需要 7z/7za" >&2; exit 2; }
    mkdir -p "$OUT"
    stamp="$(date +%Y%m%d-%H%M)"
    plain="$(mktemp -u).zip"
    seed="$OUT/种子.7z"
    tar -C "$SOURCE" -czf "$plain.tar.gz" . 2>/dev/null || true
    # 优先 zip（跨平台恢复更顺），没有 zip 就退回 tar.gz
    if command -v zip >/dev/null 2>&1; then
      ( cd "$SOURCE" && zip -qr "$plain" . )
      rm -f "$plain.tar.gz"
    else
      mv "$plain.tar.gz" "$plain"
    fi
    rm -f "$seed"
    "$SEVENZIP" a -t7z -mhe=on "-p$PASSWORD" -mx=0 "$seed" "$plain" >/dev/null
    rm -f "$plain"
    echo "种子完成：$seed（已加密）"
    heartbeat "$OUT"
    ;;

  heartbeat)
    heartbeat "$OUT"
    ;;

  wake)
    [ -n "$SEED" ] || SEED="$OUT/种子.7z"
    [ -f "$SEED" ] || { echo "wake: 找不到 $SEED" >&2; exit 2; }
    [ -n "$TARGET" ] || { echo "wake: 要给 --target" >&2; exit 2; }
    [ -n "$SEVENZIP" ] || { echo "wake: 需要 7z/7za" >&2; exit 2; }
    if [ -z "$PASSWORD" ]; then read -r -s -p '输入种子密码: ' PASSWORD; echo; fi
    tmp="$(mktemp -d)"
    echo '解密中…'
    "$SEVENZIP" x "-p$PASSWORD" -y "-o$tmp" "$SEED" >/dev/null || { echo '密码不对，或包坏了' >&2; exit 1; }
    inner="$(find "$tmp" -maxdepth 1 -name '*.zip' -o -maxdepth 1 -name '*.tar.gz' | head -n 1)"
    [ -n "$inner" ] || { echo '包里没有归档' >&2; exit 1; }
    mkdir -p "$TARGET"
    case "$inner" in
      *.zip) ( cd "$TARGET" && unzip -oq "$inner" ) ;;
      *.tar.gz) tar -xzf "$inner" -C "$TARGET" ;;
    esac
    echo "已恢复：$TARGET"
    [ -f "$TARGET/START-HERE.md" ] && { echo; echo '--- START-HERE.md 前 20 行 ---'; head -n 20 "$TARGET/START-HERE.md"; }
    echo "临时目录（可删）：$tmp"
    ;;

  *) echo "用法: pack | wake | heartbeat" >&2; exit 2 ;;
esac