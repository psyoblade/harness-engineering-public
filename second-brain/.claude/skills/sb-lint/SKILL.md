---
name: sb-lint
description: "second-brain wiki 페이지를 결정적 규칙(frontmatter, 허용 값, 링크, index, 민감 패턴)으로 검사한다. '/sb-lint', 'wiki 검사' 처럼 이름을 불러 요청하거나 sb-compile 이 check 단계에서 부른다. 고치지 않고 보고만 한다."
allowed-tools: Bash Read
---

# SB Lint Skill
wiki 저장소를 스크립트 하나로 검사하고 결과를 요약한다. 판정은 스크립트가 하며, 이 스킬은 고치지 않는다.

## 실행
```
"<pwsh>" -NoProfile -File "<scripts>/sb-lint.ps1"                    # wiki 전체와 index.md
"<pwsh>" -NoProfile -File "<scripts>/sb-lint.ps1" "<페이지.md>" ...   # 지정한 페이지만(index 검사 제외)
```
`<scripts>` 는 이 스킬 Base directory 의 `scripts/` 다. wiki 경로는 `SECOND_BRAIN_WIKI` 또는 `~/.claude/second-brain.json` 의 `wiki` 다. `<pwsh>` 는 `bash ~/.claude/skills/pick-your-brain/scripts/resolve-paths.sh` 가 낸 `PWSH=` 경로다(PATH 에 pwsh 가 없을 수 있다). 따옴표로 감싸 쓴다.

## 검사 항목
| 규칙 | 내용 |
|---|---|
| `location`, `file-name` | 페이지 폴더 바로 아래, 영문 kebab 이름. decisions 는 날짜를 앞에 붙인다 |
| `frontmatter`, `required-field` | type, title, domain, tags, status, updated, source_refs |
| `type`, `domain`, `tags`, `status`, `updated` | 폴더와 같은 type, `schema/domains.md`·`tags.md` 의 값(tags 1~6개), 허용 status, 날짜 형식 |
| `source-refs` | 1개 이상, `<source>:<id>` 형식 |
| `relation`, `broken-link` | 관계 필드와 본문 상대 링크가 실제 페이지를 가리킨다 |
| `index` | 모든 페이지가 `index.md` 에 한 번 있고, index 링크가 살아 있다 |
| `sensitive:<규칙>` | 마스킹 규칙의 금지 패턴과 OneDrive·raw 경로(값은 출력하지 않는다) |
| `stale`, `length`(WARN) | 180일 넘은 reviewed 페이지, 너무 긴 본문 |

## 보고
`errors=` 와 `warnings=` 개수, 규칙별 건수, 첫 몇 건의 위치를 3~5줄로 알린다. 종료 코드 1 이면 ERROR 가 있다.
