#!/usr/bin/env bash
# Claude Code 세션 기록(jsonl)에서 사용자 프롬프트 시각을 읽어 세션 기간을 로컬 날짜로 출력한다.
# 사용: session-dates.sh <세션 id>
# 출력: START=yyyy-MM-dd (첫 프롬프트), END=yyyy-MM-dd (kb-capture 를 부른 프롬프트 직전의 프롬프트. 프롬프트가 하나뿐이면 그것)
#   지금 프롬프트는 kb-capture 를 부른 요청이라 제외한다. 며칠 지난 세션을 열어 저장해도 작업한 날짜가 남는다.
#   타임스탬프는 UTC 라 date 로 로컬 시간대(KST 등)로 바꾼다. 날짜를 구하지 못하면 아무것도 출력하지 않고 exit 1.
id=$1
case $id in '' | *'${'* | */* | *..*) exit 1 ;; esac

f=""
for c in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$id".jsonl; do
  [ -f "$c" ] && { f=$c; break; }
done
[ -n "$f" ] || exit 1

# 사람이 입력한 프롬프트 줄만 고른다 (도구 결과, 알림, 서브에이전트 줄 제외). 줄의 마지막 timestamp 가 메시지 시각이다.
mapfile -t ts < <(grep '"origin":{"kind":"human"}' "$f" | grep '"isSidechain":false' |
  sed -nE 's/.*"timestamp":"([^"]+)".*/\1/p')
n=${#ts[@]}
[ "$n" -gt 0 ] || exit 1

last=$((n - 1))
[ "$n" -ge 2 ] && last=$((n - 2))
start=$(date -d "${ts[0]}" +%F 2>/dev/null) || exit 1
end=$(date -d "${ts[$last]}" +%F 2>/dev/null) || exit 1
echo "START=$start"
echo "END=$end"
