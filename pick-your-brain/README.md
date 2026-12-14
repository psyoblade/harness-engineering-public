# pick-your-brain

세션 인사이트, 메모, 웹 자료를 마스킹해 second-brain raw 폴더에 쌓는 범용 수집 스킬. kb-capture 를 일반화한 것이다.
v0.1 은 `session`, `note`, `web` 세 소스를 받는다. 릴리스 전까지 kb-capture 와 `/rest done` 은 그대로 두고, 이 스킬은 이름을 불러 요청할 때만 동작한다.

## 설치

저장소 루트에서 실행한다 (PowerShell 기준. cmd 에서는 `./` 없이 실행한다).

```powershell
./install-claude-skill.bat pick-your-brain
```

- `~/.claude/skills/pick-your-brain/` 에 SKILL.md 와 `scripts/` 를 복사한다. Claude Code 를 재시작하면 반영된다.
- 필요한 것: PowerShell 7(`pwsh`), Git Bash.
- raw 폴더 경로는 환경 변수 `SECOND_BRAIN_RAW` 또는 `~/.claude/second-brain.json` 으로 정한다.
  ```json
  { "raw": "C:\\Users\\<계정>\\OneDrive\\second-brain-raw" }
  ```
- raw 폴더에 `_schema/raw-common.md`, `_schema/masking.md`, `_schema/mask-terms.txt`, `_schema/sources/<source>.md` 가 있어야 한다. 사내 주소와 용어 목록은 이 저장소에 넣지 않고 raw 의 `_schema/` 에만 둔다.

## 사용법

| 입력 | 동작 |
|---|---|
| `/pick-your-brain` 또는 `/pick-your-brain session` | 이 세션의 인사이트·레슨을 `claude-session/<yyyy>/<yyyy-MM-dd>_<title>.md` 로 쓴다 |
| `/pick-your-brain --inbox [N]` | 수집기(second-brain wiki 의 `collectors/`)가 `_inbox` 에 쓴 파일을 소스마다 N 개(기본 5) 처리한다. Teams 다이제스트는 힌트만 달아 `teams-digest/` 로 옮기고, 메일·Jira·Confluence·Bitbucket PR 은 소스 규칙의 템플릿으로 요약해 소스 폴더에 쓴다. 실 변경 요약(jira-team, confluence-team)은 하루치 변경 중 주요 변경만 골라 쓴다. 남길 것이 없으면 `drop-inbox.ps1` 로 정리한다 |
| `/pick-your-brain note "메모"` | 메모를 마스킹해 `note/processed/` 에 쓰고 원본은 `_original/note/` 에 보관한다. 인수가 없으면 `note/inbox/` 파일을 처리한다 |
| `/pick-your-brain web <URL>` | 페이지를 요약해 `web/<yyyy>/` 에 쓴다 |

## 동작

1. raw 의 공통 규칙, 마스킹 규칙, 소스별 규칙을 읽는다. 규칙을 바꾸려면 raw `_schema/` 를 고친다.
2. `source_ref` 로 중복을 확인하고, 남기는 기준과 제외 규칙을 통과한 것만 초안으로 쓴다.
3. `write-raw.ps1` 이 마스킹(정규식 → 용어 목록 → 사람 고정 가명)과 재검사를 하고, 통과하면 raw 에 쓰고 `_state/ingest.log` 에 기록한다. 재검사에 걸리면 쓰지 않는다.

## 스크립트

| 파일 | 역할 |
|---|---|
| `Mask.psm1` | 마스킹 규칙 읽기, 치환, 사람 고정 가명, 재검사. second-brain 수집기도 이 모듈을 쓴다 |
| `mask.ps1`, `check-sensitive.ps1` | 파일 하나 마스킹, 파일 재검사(단독 실행용) |
| `write-raw.ps1` | 초안 → 마스킹·재검사 → raw 쓰기(`-2` 처리, LF) → ingest.log |
| `resolve-paths.sh` | raw 경로 결정과 검증 |
| `dedup.sh` | `source_ref` 중복 검사 |
| `session-dates.sh` | 세션 작업 날짜(kb-capture 와 같다) |

## 테스트

```powershell
pwsh -NoProfile -File pick-your-brain\tests\mask-tests.ps1
pwsh -NoProfile -File pick-your-brain\tests\skill-tests.ps1
```
합성 규칙(`tests/fixtures/schema`, `example.corp` 도메인과 가상의 게임 이름)과 공백이 든 임시 raw 폴더만 쓴다.

## 한계

- 채팅(claude.ai, 데스크톱 Chat 탭)에서는 동작하지 않는다(스크립트를 실행해야 한다).
- 사람 이름은 스킬이 `-People` 로 넘긴 것만 가명으로 바뀐다. 빠뜨린 이름은 재검사도 잡지 못하므로 보고 전에 초안을 다시 본다.
- 사내 원천(Teams 다이제스트, 메일, Jira, Confluence, Bitbucket PR)은 wiki 저장소의 수집기가 마스킹해 `_inbox` 에 쓰고, 이 스킬은 그 파일만 읽는다.

## 제거

- `~/.claude/skills/pick-your-brain/` 를 지운다.
