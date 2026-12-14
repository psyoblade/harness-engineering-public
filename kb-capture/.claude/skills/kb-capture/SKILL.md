---
name: kb-capture
description: "이 세션(채팅·코드)에서 얻은 인사이트·레슨만 골라 사내 지식기반 레포(D:/git/harness-engineering/knowledge-base)에 md 로 저장한다. `/rest done` 이 호출하거나 '인사이트 저장', 'KB 에 남겨 줘' 같은 요청에 사용. 남길 인사이트가 없으면 저장하지 않는다. 커밋·푸시는 하지 않는다."
allowed-tools: Bash Read Write
---

# KB Capture Skill
이 세션에서 얻은 인사이트와 레슨만 골라 지식기반 레포에 파일 하나로 남긴다. 카테고리 목록, 파일 규칙, 템플릿, 제외 규칙은 지식기반 레포의 `README.md` 가 정의하고, 이 스킬은 그것을 읽어서 따른다. 저장까지만 하며 `git add`·`git commit`·`git push` 는 실행하지 않는다 (커밋은 사용자가 한다).

## 대상
`KB` = `D:/git/harness-engineering/knowledge-base` (Git Bash 에서는 `/d/git/harness-engineering/knowledge-base`). 이 레포 한 곳에만 쓴다.

## Workflow
1. Precondition 체크.
   `git -C "$KB" rev-parse --is-inside-work-tree` 로 레포인지 확인하고, `$KB/README.md` 를 Read 로 읽는다. 둘 중 하나라도 안 되면 이유를 알리고 종료한다.
2. 후보 추출.
   이 세션의 대화에서 인사이트·레슨 후보를 뽑는다. README 의 "남기는 기준"(자명하지 않고, 다시 쓸 수 있고, 근거가 있는 것)을 통과한 것만 남긴다.
   하나도 남지 않으면 "남길 인사이트 없음 — 저장하지 않음" 한 줄로 알리고 종료한다. 이것은 정상 결과다.
3. 제외 규칙 적용.
   README 의 "남기지 않는 것"에 해당하는 내용(자격증명, 특정 개인에 대한 평가·인사·갈등, 고객 데이터)은 빼거나 일반화한다. 빼고 나서 남는 것이 없으면 2번처럼 종료한다.
4. 카테고리 선택.
   README 의 카테고리 표에서 고른다. 맞는 곳이 없으면 만들지 말고, 어떤 카테고리를 추가하면 좋을지 한 줄로 제안하고 멈춘다 (표 수정은 사용자가 한다).
5. 중복 확인.
   세션 식별자(아래)로 `grep -rl "session: <식별자>" "$KB" --include=*.md` 를 실행한다. 이미 있으면 새로 만들지 않고 기존 경로만 알린다.
6. 날짜 확인.
   Claude Code 이면 `bash "<scripts>/session-dates.sh" "${CLAUDE_SESSION_ID}"` 를 실행한다 (`<scripts>` 는 Base directory 의 `scripts/`).
   - 성공하면 `START=`(세션 첫 프롬프트 날짜), `END=`(kb-capture 를 부른 프롬프트 직전 프롬프트의 날짜)를 쓴다. 며칠 지난 세션을 열어 저장해도 작업한 날짜가 남는다.
   - 실패하거나(exit 1) 채팅이면 `date +%F` 의 오늘 날짜를 START, END 로 쓴다.
7. 파일 쓰기.
   `$KB/<category>/<END>_<english-title>.md` 로 Write 한다. 같은 이름이 있으면 `-2`, `-3` 을 붙인다. 카테고리 폴더가 없으면 `mkdir -p` 한다.
   README 의 템플릿을 그대로 따르고 `status: draft` 로 쓴다. `date:` 는 END 로 쓰고, `session:` 줄 아래에 `session_start: <START>`, `session_end: <END>` 두 줄을 덧붙인다. 본문은 40줄 이내이고, 항목마다 (검증) 또는 (미검증) 을 붙인다. 주제가 뚜렷이 갈리면 카테고리별로 나눠 최대 3개까지 쓴다.
8. 보고.
   저장한 경로와 한 줄 요약을 알리고, "`git -C <KB> diff` 로 확인한 뒤 직접 커밋하세요"라고 안내한다.

## 세션 식별자
- Claude Code: `${CLAUDE_SESSION_ID}`. 값이 치환되지 않고 `${` 로 보이면 `<프로젝트 폴더명> <yyyy-MM-dd>` 를 쓴다.
- 채팅: 채팅 제목과 날짜. URL 을 알면 URL 을 쓴다.

## 규칙
- `$KB` 안에서 새로 만드는 md 파일 하나 외에는 어떤 파일도 만들거나 고치지 않는다. README 도 고치지 않는다.
- 커밋·푸시는 하지 않는다.
- 대화에서 확인되지 않은 것은 추측해서 쓰지 않는다. 근거가 없으면 (미검증) 으로 표시하거나 뺀다.
- 결과는 3~5줄로 짧게 보고한다.
