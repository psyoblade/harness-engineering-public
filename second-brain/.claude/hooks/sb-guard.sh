#!/usr/bin/env bash
# Claude Code PreToolUse(Write|Edit|MultiEdit) 훅: second-brain 의 raw 와 wiki 를 지킨다.
# - raw: _schema/, _state/, note/inbox/ 밖의 파일을 편집 도구로 쓰지 못하게 한다(raw 는 write-raw.ps1 로만 쓴다).
# - wiki: 페이지 폴더와 index.md·log.md 에 쓰는 내용에 금지 패턴(사내 주소, 자격증명, raw 경로 등)이 있으면 막는다.
#   판정은 sb-guard.ps1(Test-Sensitive -ForWiki)이 하고, 값은 출력하지 않는다.
# 그 밖의 경로는 pwsh 를 띄우지 않고 바로 통과한다.
# pwsh 위치. PATH 에 없을 수 있다(Store 판은 WindowsApps 실행 별칭에만 있다)
find_pwsh() {
  local c
  for c in "$(command -v pwsh 2>/dev/null)" "$(command -v pwsh.exe 2>/dev/null)" \
           "${LOCALAPPDATA:+$LOCALAPPDATA/Microsoft/WindowsApps/pwsh.exe}" \
           "$HOME/AppData/Local/Microsoft/WindowsApps/pwsh.exe" \
           "${ProgramFiles:-C:/Program Files}/PowerShell/7/pwsh.exe" "/c/Program Files/PowerShell/7/pwsh.exe"; do
    [ -n "$c" ] || continue
    command -v cygpath >/dev/null 2>&1 && c=$(cygpath -u "$c")
    if [ -e "$c" ] || [ -L "$c" ]; then echo "$c"; return 0; fi
  done
  return 1
}
input=$(cat)

unjson() { sed -e 's/\\"/"/g' -e 's/\\\\/\\/g'; }
norm() { printf '%s' "$1" | sed -e 's#\\#/#g' -e 's#^/\([A-Za-z]\)/#\1:/#' -e 's#/*$##' | tr 'A-Z' 'a-z'; }
field() { grep -oE "\"$1\": *\"(\\\\.|[^\"\\\\])*\"" | head -1 | sed -E "s/^\"$1\": *\"//; s/\"$//" | unjson; }

file=$(printf '%s' "$input" | field file_path)
[ -z "$file" ] && exit 0
f=$(norm "$file")

cfg="$HOME/.claude/second-brain.json"
raw=${SECOND_BRAIN_RAW:-}
wiki=${SECOND_BRAIN_WIKI:-}
if [ -f "$cfg" ]; then
  [ -z "$raw" ] && raw=$(field raw <"$cfg")
  [ -z "$wiki" ] && wiki=$(field wiki <"$cfg")
fi
raw=$(norm "$raw")
wiki=$(norm "$wiki")

if [ -n "$raw" ]; then
  case "$f/" in
  "$raw"/*)
    rel=${f#"$raw"/}
    case "$rel" in
    _schema/* | _state/* | note/inbox/*) exit 0 ;;
    esac
    echo "[sb-guard] raw 의 이 위치는 편집 도구로 쓸 수 없다($rel). raw 는 pick-your-brain 의 write-raw.ps1 로만 쓴다." >&2
    exit 2
    ;;
  esac
fi

if [ -n "$wiki" ]; then
  case "$f/" in
  "$wiki"/*)
    rel=${f#"$wiki"/}
    case "$rel" in
    topics/* | systems/* | projects/* | decisions/* | lessons/* | questions/* | index.md | log.md) ;;
    *) exit 0 ;;
    esac
    if ! pw=$(find_pwsh); then
      echo "[sb-guard] pwsh 가 없어 wiki 쓰기를 검사하지 못했다. PowerShell 7 을 설치한다." >&2
      exit 2
    fi
    printf '%s' "$input" | "$pw" -NoProfile -File "$(dirname "$0")/sb-guard.ps1" -Rel "$rel"
    exit $?
    ;;
  esac
fi
exit 0
