---
name: sb-compile
description: "second-brain raw(와 기존 KB)에서 새로 생기거나 바뀐 것을 wiki 페이지로 정리하고 index.md·log.md 를 갱신해 compile/<날짜> 브랜치에 커밋·푸시한다. '/sb-compile', 'sb-compile 돌려 줘' 처럼 이름을 불러 요청할 때만 사용한다. main 에는 직접 커밋하지 않는다."
allowed-tools: Bash Read Write Edit
---

# SB Compile Skill
raw 에서 바뀐 것만 골라 wiki 페이지로 정리한다. 무엇이 바뀌었는지(plan)와 상태 기록(state)은 스크립트가, 페이지를 쓰는 일(draft)은 LLM 이, 검사(check)는 sb-lint 가 한다. 페이지 규칙은 wiki 의 `AGENTS.md` 와 `schema/` 가 정의하고, 이 스킬은 그것을 읽어서 따른다.

## 호출
```
/sb-compile                          # raw 만
/sb-compile --legacy ai-workflow     # raw + 기존 KB 의 그 분류(쉼표로 여러 개, all 은 전부)
/sb-compile --limit 10               # 한 번에 다룰 파일 수 상한(기본 20)
```

## Workflow
`<scripts>` 는 이 스킬 Base directory 의 `scripts/` 다. `<pyb>` 는 `~/.claude/skills/pick-your-brain/scripts`, `<lint>` 는 `~/.claude/skills/sb-lint/scripts` 다. 경로에 공백이 있으므로 항상 따옴표로 감싼다. `<pwsh>` 는 `resolve-paths.sh` 가 낸 `PWSH=` 경로다(PATH 에 pwsh 가 없을 수 있다). 따옴표로 감싸 쓴다.

1. 준비.
   - `bash "<pyb>/resolve-paths.sh"` 로 `RAW`, `RAW_WIN`, `WIKI`, `WIKI_WIN` 을 얻는다. `WIKI=` 가 없으면 멈춘다.
   - wiki 에서 `git status --porcelain` 이 비어 있고 기본 브랜치(master 또는 main)인지 확인한다. 아니면 이유를 알리고 멈춘다. `git pull --ff-only` 한다.
   - `"<pwsh>" -NoProfile -File "<scripts>/sb-state.ps1" -Sync` 로 병합된 이전 PR 을 확정한다.
2. plan.
   `"<pwsh>" -NoProfile -File "<scripts>/sb-plan.ps1" [-Legacy <분류>] -Limit <n> -Out "<임시 폴더>/plan.tsv"` (임시 폴더는 `cygpath -w "$(mktemp -d)"`). 후보가 0 이면 "바뀐 것 없음"으로 끝낸다.
3. 규칙 읽기.
   wiki 의 `AGENTS.md`, `schema/types.md`, `schema/domains.md`, `schema/tags.md`, `index.md` 를 읽는다. 기존 페이지 목록은 `ls` 로 본다.
4. 브랜치. compile 브랜치는 한 번에 하나만 연다(병합 전 브랜치를 여럿 두면 index.md·log.md 가 충돌하고, master 에 없는 페이지와 같은 주제의 페이지가 또 생긴다).
   - `"<pwsh>" -NoProfile -File "<scripts>/sb-state.ps1" -Open` 이 `OPEN=<브랜치>` 를 내면 그 브랜치에 이어 쓴다: `git checkout <브랜치>` 후 `git pull --ff-only origin <브랜치>`. 그 브랜치에서 이미 만든 페이지가 보이므로 같은 주제는 그 페이지에 더한다. 원격에 그 브랜치가 없으면(PR 을 반려하고 `-Reject` 를 안 했을 때) 기본 브랜치로 돌아와 멈추고 "`sb-state.ps1 -Reject -Branch <브랜치>` 필요"라고 알린다.
   - `OPEN=` 이 비어 있으면 `git checkout -b compile/<yyyy-MM-dd>` (로컬·원격에 이미 있으면 `-2`, `-3`).
5. draft(후보마다).
   - plan 의 경로를 Read 로 읽는다. raw 는 마스킹된 사본이다. 기존 KB 는 마스킹 전이므로 거름망을 특히 지킨다. `_original/` 은 읽지 않는다.
   - wiki 에 남길 지식(결정, 시스템 구조·함정, 레슨, 주제 정리, 자주 묻는 질문)이 있으면 기존 페이지를 고치거나 새 페이지를 만든다. 같은 주제가 이미 있으면 새로 만들지 않고 그 페이지에 더한다. 문서 단위 소스(`confluence`)는 raw 파일이 갱신되면 `grep -rl "confluence:<키>"` 로 그 `source_ref` 를 인용한 wiki 페이지를 먼저 찾아 그 페이지를 갱신한다(지금 문서에 없는 내용은 뺀다). 잡담·일시적 상태뿐이면 페이지를 만들지 않는다(그 파일도 처리한 것으로 기록된다).
   - 페이지는 `schema/types.md` 의 frontmatter 와 타입별 템플릿을 그대로 따른다. `domain`·`tags` 는 schema 목록의 값만, `status: draft`, `updated` 는 오늘. 짧게(대개 60줄 이내) 결론·근거·출처 먼저.
   - 거름망(AGENTS.md): 자격증명·호스트·IP·내부 URL 금지, 사람 이름은 역할로, 개인 평가 제외, 수치·매출·고객 정보·론칭 일정·미공개 코드명 제외, 근거가 하나뿐인 주장에 `(단일 출처)`. 마스킹 자리 표시(`<HOST>` 등)는 그대로 둔다.
   - `source_refs` 는 wiki 형식으로 쓴다: `session:<id>` → `session:<raw frontmatter 의 session_end>`, `web:<URL>` → `web:<도메인>`, `legacy-kb:<경로>`·`teams-digest:<날짜>`·`note:<키>`·수집기 키(`mail:<해시>`, `jira:<이슈 키>`, `confluence:<페이지 id>`, `bitbucket-pr:<프로젝트>/<저장소>#<번호>`, `jira-team:<날짜>`)는 그대로. 원문 URL 은 쓰지 않는다(키로 찾아간다). OneDrive·raw 경로는 쓰지 않는다.
   - 관계(`related`, `part_of`, `depends_on`, `decided_in`, `supersedes`)는 실제 있는 wiki 상대 경로만 쓴다.
6. index·log.
   - `index.md` 의 타입 절에 새 페이지를 `- [제목](경로) — domain · 한 줄 요약` 으로 넣고, 고친 페이지의 줄은 요약만 맞춘다. 절 안은 경로 순.
   - `log.md` 끝에 `- <yyyy-MM-dd> | 반영한 source_ref <n>건 | 페이지 +<생성> ~<수정> | <브랜치>` 를 덧붙인다(이어 쓴 브랜치도 실행마다 한 줄).
7. check.
   `"<pwsh>" -NoProfile -File "<lint>/sb-lint.ps1"` 를 돌린다. ERROR 가 있으면 고치고 다시 돌린다. 두 번 고쳐도 남으면 커밋하지 않고 멈춰서 규칙 이름과 위치를 알린다(브랜치는 남긴다).
8. apply.
   - 바꾼 wiki 파일만 `git add` 하고 `docs: compile <yyyy-MM-dd> (source_ref <n>건, +<생성> ~<수정>)` 로 커밋한다. 메시지 끝에 사용자 지침의 공동 저자 줄을 붙인다.
   - `git push -u origin <브랜치>` 한 뒤 기본 브랜치로 돌아온다. 이미 열린 PR 이 있으면 이 커밋이 그 PR 에 더해진다.
   - `"<pwsh>" -NoProfile -File "<scripts>/sb-state.ps1" -Mark -PlanFile "<plan.tsv>" -Branch <브랜치> -Commit <커밋 sha>` 로 PR 대기를 기록한다. 임시 폴더를 지운다.
9. 보고.
   후보 수(`--limit` 에 걸렸으면 남은 것이 있다고), 브랜치(새로 만들었는지 이어 썼는지), 만든·고친 페이지 경로, 페이지로 만들지 않은 파일 수, lint 결과, "Bitbucket 에서 <브랜치> → 기본 브랜치 PR 을 여세요(이미 열려 있으면 커밋이 더해졌다)"를 5줄 안팎으로 알린다.

## 반려·재실행
- PR 을 반려했으면 `sb-state.ps1 -Reject -Branch compile/<날짜>` 로 그 파일들을 다시 후보로 돌린다.
- 병합 확인은 다음 실행의 `-Sync` 가 한다(squash 병합은 판정하지 못한다. merge commit 으로 병합한다).

## 규칙
- 기본 브랜치에 직접 커밋·푸시하지 않는다. `compile/<날짜>` 브랜치에만 커밋한다. 병합 전 compile 브랜치가 있으면 새로 만들지 않고 그 브랜치에 이어 커밋한다.
- 후보가 `--limit` 보다 많으면 남은 것은 다음 실행이 처리한다. 반복 실행해도 같은 브랜치에 이어 쌓이므로 중복·충돌이 생기지 않는다.
- raw 는 고치지 않는다. 상태는 `sb-state.ps1` 로만 바꾼다. `_original/`, `_state/people.tsv`, `people.salt`, `teams-users.tsv`, `_schema/mask-terms.txt` 는 읽지 않는다.
- wiki 의 `docs/`, `spike/`, `collectors/`, `eval/` 은 compile 대상이 아니다. `schema/` 는 새 tag·domain 이 꼭 필요할 때만 같은 커밋에서 고친다.
- 사람을 페이지로 만들지 않는다. 근거가 없는 내용은 쓰지 않는다.
