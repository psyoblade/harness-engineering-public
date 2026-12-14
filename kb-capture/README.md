# kb-capture

세션(Claude Code)에서 얻은 인사이트·레슨만 골라 사내 지식기반 레포에 md 파일로 저장하는 스킬.
`/rest done` 이 호출한다. 남길 인사이트가 없으면 저장하지 않는다.

## 설치

저장소 루트에서 실행한다 (PowerShell 기준. cmd 에서는 `./` 없이 실행한다).

```powershell
./install-claude-skill.bat kb-capture
```

- `~/.claude/skills/kb-capture/SKILL.md` 를 복사한다. Claude Code 를 재시작하면 반영된다.
- 저장 대상 레포는 `D:/git/harness-engineering/knowledge-base` 로 고정돼 있다. 다른 곳을 쓰려면 SKILL.md 의 `KB` 경로를 고친다.

## 사용법

| 입력 | 동작 |
|---|---|
| `/kb-capture` | 이 세션의 인사이트를 골라 지식기반에 저장한다 |
| `/rest done` | 작업을 끝내면서 `kb-capture` 를 먼저 호출한다 ([rest/README.md](../rest/README.md)) |

- "인사이트 저장", "KB 에 남겨 줘" 같은 말로도 호출된다.
- 커밋·푸시는 하지 않는다. 저장 후 지식기반 레포에서 `git diff` 로 확인하고 직접 커밋한다.

## 동작

1. 지식기반 레포의 `README.md` 를 읽는다. 카테고리 목록, 파일 규칙, 템플릿, 남기는 기준과 제외 규칙이 거기에 있고, 이 스킬은 그것을 따른다. 규칙을 바꾸려면 레포의 README 를 고친다.
2. 인사이트·레슨 후보를 뽑아 기준과 제외 규칙을 적용한다. 남는 것이 없으면 저장하지 않고 끝낸다.
3. 카테고리를 고르고, 같은 세션으로 저장한 파일이 있는지 확인한 뒤, `<category>/<yyyy-MM-dd>_<english-title>.md` 로 `status: draft` 저장한다.
   - 날짜는 오늘이 아니라 세션에서 작업한 날짜다. `scripts/session-dates.sh` 가 세션 기록(`~/.claude/projects/*/<세션 id>.jsonl`)의 사용자 프롬프트 시각을 로컬 시간대로 바꿔, kb-capture 를 부른 프롬프트 직전 프롬프트의 날짜를 파일명과 `date:` 에 쓴다. 첫 프롬프트 날짜와 함께 frontmatter 에 `session_start`, `session_end` 로도 남긴다.
   - 세션 기록을 찾지 못하거나 채팅이면 오늘 날짜를 쓴다.

## 한계

- 채팅(claude.ai, 데스크톱 Chat 탭)에는 `~/.claude/skills` 의 스킬이 없다. 채팅에서는 "KB 캡처해 줘" 와 Project instructions 로 같은 규칙을 따르게 한다 ([rest/README.md](../rest/README.md) 의 "인사이트 저장").
- 대상 레포가 작업 폴더 밖이라 Claude Code 가 쓰기 승인을 물을 수 있다.
- `/rest done` 은 `kb-capture` 가 설치돼 있지 않으면 저장을 건너뛰고 나머지를 진행한다.
- 이 저장소(개인 GitHub)에는 스킬만 있다. 지식기반의 내용과 사내 주소는 넣지 않는다.

## 제거

- `~/.claude/skills/kb-capture/` 를 지운다.
