# statusline

Claude Code 상태줄(statusLine)을 모듈별 조각으로 조립하는 래퍼를 형상관리하는 모듈.
훅도 스킬도 아니다. 전역 `statusLine` 설정과 그것이 실행하는 래퍼 스크립트를 저장소에서 관리하고, 덮어써졌을 때 명령 한 줄로 복구하기 위한 것이다.

## 왜 필요한가

`statusLine` 은 하나만 지정할 수 있다. 모듈마다 상태줄에 표시할 것이 생기면 하나의 래퍼가 모아서 실행해야 한다.
래퍼를 `statusLine` 에 한 번 등록해 두면, 각 모듈은 자기 조각(`<모듈>.statusline.sh`)만 설치하면 된다.

## 구성

| 파일 | 설치 위치 | 설명 |
|---|---|---|
| `.claude/hooks/statusline.sh` | `~/.claude/hooks/` | 래퍼. 조각을 이름순으로 실행하고, 그 아래에 upstream 출력을 붙인다 |
| `learning-mode/.claude/hooks/learning-mode.statusline.sh` | `~/.claude/hooks/` | 조각. 학습 모드가 켜져 있으면 `📚 학습 모드 ON` |
| `rest/.claude/hooks/rest.statusline.sh` | `~/.claude/hooks/` | 조각. 명령 목록(`/rest short·long·done`, `/kb-capture`, `/compact`, `/clear`)을 보여 주고, 점심 전에는 `/rest short`, 퇴근 전에는 `/rest long` 을 강조한다 |
| (저장소 밖) `~/.claude/statusline-upstream` | `~/.claude/` | 이어 붙일 기존 상태줄 명령 한 줄. PC마다 달라서 저장소에 두지 않는다 |
| `set-claude-statusline.ps1` | 설치하지 않음 | `settings.json` 의 `statusLine` 을 래퍼로 등록·복구 |

hooks 폴더에 두는 이유: `install-claude-hook.bat` 이 `.claude/hooks/*` 를 `~/.claude/hooks/` 로 복사하고, `hooks.json` 이 없으면 `settings.json` 을 건드리지 않는다. 설치기를 고치지 않고 배포하기 위한 배치일 뿐이다. Claude Code 는 `settings.json` 에 등록된 것만 훅으로 실행하므로 이 파일들은 훅으로 실행되지 않는다 (상태줄로만 실행된다).

## 설치

저장소 루트에서 실행한다 (PowerShell 기준).

```powershell
./install-claude-hook.bat statusline      # 래퍼
./install-claude-hook.bat learning-mode   # 조각 (학습 모드 표시)
./install-claude-hook.bat rest            # 조각 (/rest 힌트)
pwsh -NoProfile -ExecutionPolicy Bypass -File statusline/set-claude-statusline.ps1 -Upstream 'D:/claude/claude-buddy/statusline/buddy-status.sh'
```

- `-Upstream` 은 기존에 쓰던 상태줄 명령이다. 없으면 생략한다. 한 번 저장하면 `~/.claude/statusline-upstream` 에 남으니 다음부터는 생략해도 된다.
- 등록 스크립트는 `statusLine` 의 `padding`, `refreshInterval` 을 유지하고, 바뀐 것이 있을 때만 `settings.json.bak-<시각>` 으로 백업한다. 다른 설정은 유지한다.
- 이전에 수동으로 만든 `~/.claude/statusline-learning-mode.sh` 래퍼는 이 모듈이 대체한다. 새 상태줄이 정상인 것을 확인한 뒤 지운다.
- Claude Code 를 재시작하면 반영된다.

## 조각 추가하는 법

모듈의 `.claude/hooks/<모듈>.statusline.sh` 를 만들고 `./install-claude-hook.bat <모듈>` 로 설치한다. 이름순으로 실행되니 순서를 바꾸려면 파일명 앞에 숫자를 붙인다.

- 표시할 줄을 stdout 으로 낸다. 보여 줄 것이 없으면 아무것도 내지 않는다.
- 상태줄 JSON 은 변수 `$input` 에 들어 있다.
- 래퍼가 `source` 하므로 **`exit` 를 쓰지 않는다.** 변수 이름은 `_` 로 시작해 충돌을 피한다.
- 외부 명령(`cat`, `date`, `jq` 등)을 피하고 bash 내장 기능을 쓴다. 이유는 아래 성능 항목.

## 복구

다른 도구가 `statusLine` 을 덮어쓰면 등록 스크립트를 다시 실행한다.

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File statusline/set-claude-statusline.ps1
```

- 이미 등록돼 있으면 아무것도 바꾸지 않는다. 덮어써졌으면 래퍼로 되돌리고, 이전 명령과 백업 경로를 출력한다.
- upstream 설정(`~/.claude/statusline-upstream`)은 그대로 남아 있어서 다시 줄 필요가 없다.
- `settings.json` 전체가 옛 상태로 돌아갔다면(`bun run backup restore` 등) 훅 설치기들(`git-guard`, `learning-mode`, `rest`)도 다시 실행한다.

claude-buddy 가 `statusLine` 을 덮어쓰는 동작 (소스 확인 기준):

| 동작 | 래퍼 |
|---|---|
| `bun run install-buddy` (재설치·업그레이드) | 덮어쓴다 |
| `/buddy statusline on`, `/buddy statusline combined` | 덮어쓴다 |
| `/buddy statusline off`, `disable`, `uninstall` | 명령에 "buddy" 가 들어 있을 때만 지우므로 래퍼는 그대로다 |

## 성능과 한계

- 상태줄은 `refreshInterval` 마다(보통 1초) 실행된다. 이 PC(Windows, Git Bash)에서는 bash 프로세스 하나를 띄우는 데 약 0.16초가 든다. 조각을 프로세스로 실행하면 래퍼 한 번에 약 1.9초가 걸렸고, `source` 로 바꾸니 조각이 없을 때와 거의 같다(0.32초 → 0.33초). 그래서 조각은 `source` 하고 외부 명령을 쓰지 않는다.
- 상태줄은 Claude Code 터미널(CLI)의 하단 바다. 채팅(claude.ai, 데스크톱 Chat 탭)에는 상태줄이 없다. 데스크톱 앱의 Code 탭과 VS Code 확장은 `statusLine` 을 실행하지 않는다는 보고가 있다 ([#41456](https://github.com/anthropics/claude-code/issues/41456), [#20207](https://github.com/anthropics/claude-code/issues/20207)). 이슈 기준이라 공식 확인은 못 했으니, 쓰는 화면에서 상태줄이 보이는지 먼저 확인한다.
- 조각 하나가 `exit` 하면 래퍼가 끝나서 그 뒤의 조각과 upstream 이 나오지 않는다.
- upstream 이 느린 경우(예: claude-buddy 는 터미널 폭을 알아내려고 프로세스를 여러 개 띄운다)는 래퍼가 아니라 upstream 의 비용이다.
- Windows 에서는 Claude Code 가 Git Bash 로 실행한다. WSL 의 Claude Code 에는 따로 설치해야 한다.

## 제거

- `settings.json` 의 `statusLine` 을 원래 명령으로 되돌리거나 지운다.
- `~/.claude/hooks/statusline.sh`, `~/.claude/hooks/*.statusline.sh`, `~/.claude/statusline-upstream` 를 지운다.
