#!/usr/bin/env bash
# statusLine 조각: 자리를 비우기 전후에 쓰는 명령 목록을 상태줄에 보여 준다.
#   항상 목록을 보여 주고, 11:30~12:30 에는 /rest short, 17:30~19:00 에는 /rest long 을 강조한다.
# statusline 모듈의 래퍼가 source 하므로 exit 를 쓰지 않고, 변수는 _ 로 시작해 충돌을 피한다.
printf -v _hm '%(%H%M)T' -1
_hm=$((10#$_hm))
_s='/rest short'
_l='/rest long'
_on=$'\033[1;33m'
_off=$'\033[0;2m'
if   [ "$_hm" -ge 1130 ] && [ "$_hm" -lt 1230 ]; then _s="${_on}${_s}${_off}"
elif [ "$_hm" -ge 1730 ] && [ "$_hm" -lt 1900 ]; then _l="${_on}${_l}${_off}"
fi
printf '\033[2m🛌 %s · %s · /rest done · /kb-capture · /compact · /clear\033[0m\n' "$_s" "$_l"
