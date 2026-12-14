#!/usr/bin/env bash
# Claude Code statusLine 래퍼: 조각이 내는 줄을 위에, upstream 상태줄 출력을 그 아래에 이어 붙인다.
# 조각: 이 파일과 같은 폴더(~/.claude/hooks/)의 *.statusline.sh 를 이름순으로 source 한다. 각 모듈이 자기 조각을 설치한다.
#   조각은 표시할 줄을 stdout 으로 내고(보여 줄 것이 없으면 아무것도 내지 않는다), 상태줄 JSON 은 변수 $input 에 들어 있다.
#   source 하므로 exit 를 쓰지 않고 외부 명령(cat, date 등)을 피한다. Windows 에서는 프로세스 하나에 약 0.15초가 들고 상태줄은 1초마다 갱신된다.
# upstream: ~/.claude/statusline-upstream 의 첫 줄 명령 (예: claude-buddy 의 buddy-status.sh).
#   PC마다 경로가 달라서 저장소에 두지 않는다. 없으면 조각만 표시한다.
read -r -d '' input
dir=${0%/*}

for seg in "$dir"/*.statusline.sh; do
  [ -f "$seg" ] || continue
  . "$seg"
done

UP="$dir/../statusline-upstream"
if [ -s "$UP" ]; then
  read -r cmd < "$UP"
  cmd=${cmd%$'\r'}
  [ -n "$cmd" ] && printf '%s' "$input" | eval "$cmd"
fi
exit 0
