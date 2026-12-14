#!/usr/bin/env bash
# Claude Code 훅: 세션이 시작되면 프로젝트의 작업 노트를 컨텍스트에 넣는다
# SessionStart(startup|resume|clear|compact): <프로젝트>/.claude/session-notes.md 를 출력한다.
#   노트는 /rest 스킬이 쓴다. 파일이 없거나 "진행 중인 작업 없음" 한 줄이면 아무것도 출력하지 않는다.
input=$(cat)

dir="$CLAUDE_PROJECT_DIR"
if [ -z "$dir" ]; then
  # JSON 의 cwd 는 역슬래시가 두 번씩 쓰여 있으므로 하나로 줄인다
  dir=$(grep -oE '"cwd": *"[^"]+"' <<<"$input" | head -1 | sed -E 's/.*"([^"]+)"$/\1/; s/\\\\/\\/g')
fi
[ -n "$dir" ] || exit 0
dir=$(cygpath -u "$dir" 2>/dev/null || printf '%s' "$dir")

NOTES="$dir/.claude/session-notes.md"
[ -s "$NOTES" ] || exit 0
[ "$(tr -d '[:space:]' < "$NOTES")" = "진행중인작업없음" ] && exit 0

echo "[이전 작업 노트(.claude/session-notes.md). 이어서 할 작업의 맥락이다. 사용자가 다른 작업을 시작하면 무시한다.]"
head -n 40 "$NOTES"
exit 0
