# learning-mode

AI 를 쓰면서도 학습 능력을 잃지 않도록, Claude 가 답 대신 질문과 힌트로 이끌게 하는 모드.
"학습 모드 온" / "학습 모드 오프" 로 켜고 끈다.

## 설치

저장소 루트에서 실행한다 (PowerShell 기준. cmd 에서는 `./` 없이 실행한다).

```powershell
./install-claude-hook.bat learning-mode
```

- `~/.claude/hooks/` 에 `learning-mode.sh`, `learning-mode.md`, `learning-mode.statusline.sh` 를 복사한다.
- `~/.claude/settings.json` 의 `UserPromptSubmit`, `SessionStart` 에 훅을 추가한다. 다른 훅은 유지되고, 같은 명령이 이미 등록돼 있으면 새 내용으로 교체한다 (경로 표기가 달라도 같은 명령으로 본다). 변경이 있을 때만 원본을 `settings.json.bak-<시각>` 으로 백업하고 저장한다.
- 업그레이드할 때도 같은 명령으로 다시 설치하면 된다. 다시 설치하고 Claude Code 를 재시작해야 훅 등록(`SessionStart` 등)이 반영된다.
- Claude Code 를 재시작하면 반영된다. `/hooks` 에서 등록 여부를 확인할 수 있다.

## 사용법

| 입력 | 동작 |
|---|---|
| `학습 모드 온` | 켠다. 세션마다 첫 프롬프트에 `learning-mode.md` 지침 전문이, 그 뒤로는 한 줄 리마인더가 주입된다 |
| `학습 모드 오프` | 끈다 |

- 프롬프트가 이 문구로 **시작**할 때만 토글된다. 문장 중간에 나오는 건 무시한다.
- 문구 뒤에는 공백, 줄바꿈, 문장부호만 올 수 있다 (`학습 모드 온전히 이해하고 싶어` 는 토글하지 않는다).
- 띄어쓰기는 생략해도 된다 (`학습모드온`).
- 상태는 `~/.claude/learning-mode.on` 파일 유무로 저장된다. 전역 상태라 모든 프로젝트와 세션이 공유한다. 파일 안에는 지침 전문을 이미 받은 세션 id 가 기록된다.
- 대화가 압축(compact)되거나 `/clear` 되면 다음 프롬프트에 전문을 다시 넣는다.
- `/` 로 시작하는 프롬프트(슬래시 명령)에는 주입하지 않는다. 스킬 실행이 학습 모드 지침의 영향을 받지 않게 하기 위해서다.
- 지침을 바꾸려면 `~/.claude/hooks/learning-mode.md` 를 고치면 된다. 새 세션부터 반영되고, 쓰던 세션에는 `학습 모드 온` 을 다시 입력하면 반영된다.

## 상태 표시 (statusLine)

켜져 있을 때 상태줄 맨 위에 `📚 학습 모드 ON` 을 띄우는 조각 `learning-mode.statusline.sh` 가 이 모듈에 들어 있다. `./install-claude-hook.bat learning-mode` 가 `~/.claude/hooks/` 에 복사한다.
statusLine 은 하나만 지정할 수 있어서, 조각을 모아 실행하는 래퍼는 [statusline](../statusline/README.md) 모듈이 맡는다. 설치기는 `statusLine` 설정을 건드리지 않으므로, 표시하려면 statusline 모듈을 설치하고 등록한다.

## 제거

- `settings.json` 의 `UserPromptSubmit`, `SessionStart` 에서 `learning-mode.sh` 항목을 지운다.
- `~/.claude/hooks/learning-mode.*`, `~/.claude/learning-mode.on` 을 지운다 (`learning-mode.statusline.sh` 도 함께 지워진다). 상태줄 래퍼는 [statusline](../statusline/README.md) 모듈이 관리한다.

## 참고

- Windows 에서는 Claude Code 가 훅을 Git Bash 로 실행한다. WSL 의 Claude Code 에는 따로 설치해야 한다.
- VS Code 확장에서는 `UserPromptSubmit` 훅의 컨텍스트가 모델에 전달되지 않는다는 보고가 있다 ([#49063](https://github.com/anthropics/claude-code/issues/49063)). 지침이 반영되지 않으면 CLI 에서 확인한다.
