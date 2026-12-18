#!/usr/bin/env bash
# 숫자 녹음 → DIGIT_SOUNDS
# 사용법 1) 한 파일에 "영 일 이 삼 사 오 육 칠 팔 구"를 한 단어씩 띄어서(0.4초 이상 쉬고) 녹음:
#            tools/embed_digits.sh 녹음파일
# 사용법 2) 숫자별 파일 10개를 0부터 9 순서로: tools/embed_digits.sh 0.m4a 1.m4a … 9.m4a
set -euo pipefail
cd "$(dirname "$0")/.."
THR=-38dB; MAXLEN=0.6
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
SR="silenceremove=start_periods=1:start_threshold=$THR:start_silence=0.01"
clean(){ # 앞뒤 무음 제거, 최대 0.6초, 16kHz 모노 WAV, 끝 페이드
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$1" -af "$SR,areverse,$SR,areverse,atrim=0:$MAXLEN,afade=t=out:st=$(awk "BEGIN{print $MAXLEN-0.04}"):d=0.04" -ac 1 -ar 16000 -c:a pcm_s16le "$2"; }
if [ $# -eq 10 ]; then
  i=0; for f in "$@"; do clean "$f" "$W/$i.wav"; i=$((i+1)); done
elif [ $# -eq 1 ]; then
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$1" -ac 1 -ar 16000 "$W/all.wav"
  # 무음 구간을 찾아서 소리 덩어리 10개로 나누기
  ffmpeg -hide_banner -nostats -i "$W/all.wav" -af "silencedetect=noise=$THR:d=0.25" -f null - 2>&1 \
   | awk -v T="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$W/all.wav")" '
      /silence_start/{e=$NF; if(e-s>0.05) print s, e} /silence_end/{s=$5} END{if(T-s>0.05) print s, T}' s=0 > "$W/seg"
  n=$(wc -l < "$W/seg")
  [ "$n" -eq 10 ] || { echo "소리 덩어리를 10개가 아니라 ${n}개 찾았어요. 숫자 사이를 더 띄어서 녹음해 주세요" >&2; cat "$W/seg" >&2; exit 1; }
  i=0; while read -r a b; do
    ffmpeg -nostdin -hide_banner -loglevel error -y -i "$W/all.wav" -ss "$a" -to "$b" "$W/raw$i.wav"; clean "$W/raw$i.wav" "$W/$i.wav"; i=$((i+1))
  done < "$W/seg"
else echo "파일 1개(10단어) 또는 10개를 주세요" >&2; exit 1; fi
python3 - "$W" index.html <<'PY'
import base64,re,sys,os
w,html=sys.argv[1],sys.argv[2]
urls=["data:audio/wav;base64,"+base64.b64encode(open(os.path.join(w,f"{i}.wav"),"rb").read()).decode() for i in range(10)]
src=open(html,encoding="utf-8").read()
new,n=re.subn(r"const DIGIT_SOUNDS=\[[^\]]*\];","const DIGIT_SOUNDS=["+",".join("'"+u+"'" for u in urls)+"];",src)
if n!=1: sys.exit("DIGIT_SOUNDS 줄을 못 찾았어요")
open(html,"w",encoding="utf-8").write(new); print("넣었어요:",sum(map(len,urls)),"자")
PY
for i in 0 1 2 3 4 5 6 7 8 9; do printf "%s:%ss " $i "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$W/$i.wav")"; done; echo
