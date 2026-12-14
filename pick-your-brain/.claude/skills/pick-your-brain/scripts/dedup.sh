#!/usr/bin/env bash
# source_ref 로 이미 raw 에 쓴 파일이 있는지 찾는다.
# 사용: dedup.sh <raw 폴더> <source_ref>
# 출력: 있으면 DUP=<raw 상대 경로> 를 한 줄씩 출력하고 exit 0. 없으면 아무것도 출력하지 않고 exit 1. 인수 오류는 exit 2.
# _state/ingest.log 의 write 기록과 파일 frontmatter 의 "source_ref: <값>" 줄을 둘 다 본다(로그 없이 쓴 파일도 잡으려고).
raw=$1 ref=$2
[ -n "$raw" ] && [ -n "$ref" ] && [ -d "$raw" ] || { echo "사용: dedup.sh <raw 폴더> <source_ref>" >&2; exit 2; }

found=$(
  {
    if [ -f "$raw/_state/ingest.log" ]; then
      awk -F '\t' -v r="$ref" '$3 == r && $4 == "write" { print $5 }' "$raw/_state/ingest.log"
    fi
    grep -rlxF --include='*.md' --exclude-dir=_inbox --exclude-dir=_state --exclude-dir=_schema --exclude-dir=_original \
      "source_ref: $ref" "$raw" 2>/dev/null | sed "s#^$raw/##"
  } | sort -u
)
[ -n "$found" ] || exit 1
while IFS= read -r p; do
  # 로그에는 있지만 지워진 파일은 빼지 않는다(지운 기록도 중복으로 본다)
  echo "DUP=$p"
done <<<"$found"
