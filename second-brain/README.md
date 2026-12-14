# second-brain

second-brain wiki 를 정리하고 검사하는 스킬 모음. 수집은 [pick-your-brain](../pick-your-brain/) 이 raw 폴더에 하고, 이 모듈은 raw 에서 wiki 로 옮기는 단계를 맡는다.

| 스킬 | 하는 일 | 커밋 |
|---|---|---|
| `sb-compile` | raw(와 기존 KB)에서 새로 생기거나 바뀐 것을 wiki 페이지로 정리하고 `index.md`·`log.md` 를 갱신한다 | `compile/<yyyy-MM-dd>` 브랜치에 커밋·푸시. 기본 브랜치에는 하지 않는다 |
| `sb-lint` | wiki 를 결정적 규칙(frontmatter, 허용 값, 링크, index, 민감 패턴)으로 검사한다 | 하지 않음 |

| 훅 | 언제 | 하는 일 |
|---|---|---|
| `sb-guard` | Claude Code PreToolUse(Write·Edit·MultiEdit) | raw 의 `_schema/`·`_state/`·`note/inbox/` 밖을 편집 도구로 쓰지 못하게 하고, wiki 페이지·`index.md`·`log.md` 에 쓰는 내용에 금지 패턴이 있으면 막는다(규칙 이름만 알림) |
| `pre-commit` | wiki 저장소 git 훅 | 페이지나 `index.md` 가 바뀌는 커밋이면 스테이지된 내용을 sb-lint 로 검사해 ERROR 면 막는다. Claude 밖에서 커밋해도 걸린다 |

## 설치

```powershell
./install-claude-skill.bat pick-your-brain   # 먼저. sb-lint 가 마스킹 모듈(Mask.psm1)을 쓴다
./install-claude-skill.bat second-brain
./install-claude-hook.bat second-brain                    # sb-guard
pwsh -NoProfile -File second-brain/install-wiki-hooks.ps1  # wiki 의 pre-commit(-Remove 로 해제)
```

- 필요한 것: PowerShell 7(`pwsh`), Git Bash, git.
- 경로는 환경 변수 또는 `~/.claude/second-brain.json` 으로 정한다.
  ```json
  { "raw": "<raw 폴더>", "wiki": "<wiki 저장소>", "legacy_kb": "<기존 KB 저장소, 선택>" }
  ```
  환경 변수는 `SECOND_BRAIN_RAW`, `SECOND_BRAIN_WIKI`, `SECOND_BRAIN_LEGACY_KB` 이다.
- 페이지 타입·템플릿·거름망은 wiki 저장소의 `AGENTS.md` 와 `schema/` 가 정의한다. 이 저장소에는 넣지 않는다.

## 사용법

| 입력 | 동작 |
|---|---|
| `/sb-compile` | raw 에서 바뀐 것(기본 20개까지)을 정리해 `compile/<날짜>` 브랜치로 푸시한다. PR 은 사람이 연다 |
| `/sb-compile --legacy ai-workflow` | 기존 KB 의 그 분류도 함께 다룬다(쉼표로 여러 개, `all` 은 전부) |
| `/sb-lint` | wiki 전체를 검사한다 |

## 동작

```
sb-state -Sync ─▶ sb-plan ─▶ (LLM) 페이지 작성 ─▶ sb-lint ─▶ commit·push ─▶ sb-state -Mark
 병합된 PR 확정   바뀐 파일      index·log 갱신      ERROR 면 멈춤   compile/<날짜>   PR 대기 기록
```

- 상태는 raw `_state/compile-state.json` 에 파일별 해시로 남긴다. 같은 해시는 다시 다루지 않고, 내용이 바뀌면 다시 후보가 된다.
- 병합 확인은 다음 실행에서 커밋이 원격 기본 브랜치에 들어갔는지로 판정한다(브랜치를 지워도 된다). squash 병합은 판정하지 못하므로 merge commit 으로 병합한다.
- PR 을 반려했으면 `sb-state.ps1 -Reject -Branch compile/<날짜>` 로 그 파일들을 다시 후보로 돌린다.
- LLM 은 `_original/`(마스킹 전 원본)을 읽지 않는다.

## 테스트

```powershell
pwsh -NoProfile -File second-brain/tests/compile-tests.ps1
```

## 한계(v0)
- PR 생성은 자동으로 하지 않는다(브랜치 푸시까지). 
- sb-lint 의 LLM 판정(페이지 간 모순, 중복 결정)은 아직 없다.
- sb-guard 는 Edit 의 새 문자열만 본다(편집 뒤 파일 전체는 pre-commit 이 본다). Bash 로 쓰는 경로는 막지 않는다. 실수 방지 장치이지 보안 경계가 아니다.
- sb-query, sb-eval 은 아직 없다.
