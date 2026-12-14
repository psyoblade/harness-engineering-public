#!/usr/bin/env bash
# second-brain raw 폴더 경로를 정한다. 환경 변수 SECOND_BRAIN_RAW → ~/.claude/second-brain.json 의 "raw" 순서.
# 사용: resolve-paths.sh
# 출력: RAW=<경로> (Git Bash 형식, 공백 포함 가능. 쓸 때는 항상 따옴표로 감싼다. eval 하지 않는다)
#       RAW_WIN=<경로> (Windows 형식. Read·Write 도구에 쓴다. cygpath 가 있을 때만)
#       PWSH=<pwsh 실행 파일 경로> (PATH 에 없어도 찾는다. 스킬의 <pwsh> 자리에 따옴표로 감싸 쓴다)
#       WIKI=<경로>, WIKI_WIN=<경로> (SECOND_BRAIN_WIKI → 설정 파일의 "wiki". wiki 의 schema/ 가 있을 때만 출력한다. 없으면 stderr 에 알리고 계속한다)
# raw 폴더나 _schema/raw-common.md 가 없으면 이유를 stderr 로 알리고 exit 1.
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

raw=${SECOND_BRAIN_RAW:-}
cfg="$HOME/.claude/second-brain.json"
if [ -z "$raw" ] && [ -f "$cfg" ]; then
  # "raw": "C:\\Users\\...\\second-brain-raw" 에서 값을 꺼내고 JSON 의 \\ 를 \ 로 되돌린다
  raw=$(sed -nE 's/.*"raw"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' "$cfg" | head -n 1 | sed 's/\\\\/\\/g')
fi
if [ -z "$raw" ]; then
  echo "raw 경로가 없다: SECOND_BRAIN_RAW 또는 $cfg 의 \"raw\" 를 설정한다" >&2
  exit 1
fi
command -v cygpath >/dev/null 2>&1 && raw=$(cygpath -u "$raw")
if [ ! -d "$raw" ]; then
  echo "raw 폴더가 없다: $raw" >&2
  exit 1
fi
if [ ! -f "$raw/_schema/raw-common.md" ]; then
  echo "raw 규칙 파일이 없다: $raw/_schema/raw-common.md" >&2
  exit 1
fi
echo "RAW=$raw"
command -v cygpath >/dev/null 2>&1 && echo "RAW_WIN=$(cygpath -w "$raw")"
if pw=$(find_pwsh); then echo "PWSH=$pw"; else echo "pwsh 를 찾지 못했다: PowerShell 7 을 설치한다" >&2; fi

wiki=${SECOND_BRAIN_WIKI:-}
if [ -z "$wiki" ] && [ -f "$cfg" ]; then
  wiki=$(sed -nE 's/.*"wiki"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' "$cfg" | head -n 1 | sed 's/\\\\/\\/g')
fi
[ -n "$wiki" ] && command -v cygpath >/dev/null 2>&1 && wiki=$(cygpath -u "$wiki")
if [ -n "$wiki" ] && [ -f "$wiki/schema/domains.md" ] && [ -f "$wiki/schema/tags.md" ]; then
  echo "WIKI=$wiki"
  command -v cygpath >/dev/null 2>&1 && echo "WIKI_WIN=$(cygpath -w "$wiki")"
else
  echo "wiki schema 를 찾지 못했다: domain_hint, tags_hint 를 검증하지 않는다" >&2
fi
