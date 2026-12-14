#!/usr/bin/env bash
# statusLine 조각: 학습 모드가 켜져 있으면 상태줄 맨 위에 표시한다.
# statusline 모듈의 래퍼가 source 하므로 exit 를 쓰지 않는다.
[ -f "$HOME/.claude/learning-mode.on" ] && printf '\033[1;33m📚 학습 모드 ON\033[0m\n'
