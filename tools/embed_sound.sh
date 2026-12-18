#!/usr/bin/env bash
# 녹음 파일 → 앞뒤 무음 자르기 → 최대 1.5초 → 16kHz 모노 WAV → base64 → index.html의 EMBED_SOUND
# 사용법: tools/embed_sound.sh 녹음파일 [index.html]
set -euo pipefail
IN="${1:?녹음 파일 경로를 주세요}"
HTML="${2:-$(dirname "$0")/../index.html}"
MAX=1.5          # 최대 길이(초)
THR=-40dB        # 이보다 작은 소리는 무음으로 봄
OUT="$(dirname "$0")/../sound.wav"
TMP="$(mktemp --suffix=.wav)"; trap 'rm -f "$TMP"' EXIT

# 1) 앞뒤 무음 제거 (뒤쪽은 뒤집어서 같은 방법으로)
SR="silenceremove=start_periods=1:start_threshold=$THR:start_silence=0.01"
ffmpeg -hide_banner -loglevel error -y -i "$IN" \
  -af "$SR,areverse,$SR,areverse" -ac 1 -ar 16000 -c:a pcm_s16le "$TMP"

DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TMP")
if [ -z "$DUR" ] || awk "BEGIN{exit !($DUR<0.02)}"; then
  echo "소리를 찾지 못했어요 (전부 무음?). THR 값을 낮춰 보세요" >&2; exit 1
fi

# 2) 1.5초 넘으면 자르고 끝을 살짝 페이드아웃 (딸깍 소리 방지)
if awk "BEGIN{exit !($DUR>$MAX)}"; then
  ffmpeg -hide_banner -loglevel error -y -i "$TMP" -t "$MAX" \
    -af "afade=t=out:st=$(awk "BEGIN{print $MAX-0.05}"):d=0.05" -c:a pcm_s16le "$OUT"
else
  cp "$TMP" "$OUT"
fi

# 3) base64 data URL로 index.html에 넣기
python3 - "$OUT" "$HTML" <<'PY'
import base64, re, sys
wav, html = sys.argv[1], sys.argv[2]
url = "data:audio/wav;base64," + base64.b64encode(open(wav, "rb").read()).decode()
src = open(html, encoding="utf-8").read()
new, n = re.subn(r"const EMBED_SOUND='[^']*';", "const EMBED_SOUND='" + url + "';", src)
if n != 1: sys.exit("index.html에서 EMBED_SOUND 줄을 찾지 못했어요")
open(html, "w", encoding="utf-8").write(new)
print(f"넣었어요: {len(url):,}자 (base64)")
PY
ffprobe -v error -show_entries format=duration:stream=sample_rate,channels -of default=nw=1 "$OUT"
