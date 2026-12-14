---
name: pick-your-brain
description: "세션 인사이트, 메모, 웹 자료를 마스킹해 second-brain raw 폴더에 쌓는다. '/pick-your-brain', 'pick-your-brain', 'second brain 에 넣어 줘' 처럼 이름을 불러 요청할 때만 사용한다(kb-capture 와 겹치는 '인사이트 저장', 'KB 에 남겨 줘'에는 쓰지 않는다). 남길 것이 없으면 쓰지 않는다. raw 는 git 이 아니므로 커밋하지 않는다."
allowed-tools: Bash Read Write WebFetch
---

# Pick Your Brain Skill
어떤 소스든 같은 절차로 raw 한 곳에 쌓는다. 소스별 규칙(남기는 기준, 파일 이름, 템플릿)은 raw 의 `_schema/` 가 정의하고, 이 스킬은 그것을 읽어서 따른다. 마스킹과 재검사는 `write-raw.ps1` 이 하며, 통과하지 못하면 쓰지 않는다.

## 호출
```
/pick-your-brain                 # 인수가 없으면 session
/pick-your-brain session         # 현재 세션의 인사이트·레슨
/pick-your-brain note "메모"      # 메모 한 건. 인수가 없으면 raw note/inbox/ 의 파일을 처리
/pick-your-brain web <URL>       # 외부 공개 자료 요약
/pick-your-brain --inbox [N]     # 수집기가 쓴 _inbox 파일(teams-digest, 요약형 소스, 문서 단위 confluence, 실 변경 요약 jira-team)을 소스마다 오래된 것부터 N 개(기본 5) 처리한다
```
그 밖의 소스(`teams` 등)는 아직 지원하지 않는다고 알리고 멈춘다. 메일·Jira·Confluence·Bitbucket PR 은 수집기가 `_inbox/<source>/` 에 쓰고 `--inbox` 가 처리한다.

## --inbox
`teams-digest`(원문 소스라 요약하지 않는다), 요약형 소스 `mail`, `jira`, `bitbucket-pr`, 문서 단위 소스 `confluence`, 실 변경 요약 `jira-team` 을 처리한다. 아래 Workflow 대신 이 절차를 따른다. 소스마다 따로 N 개씩 고른다.

### teams-digest
1. Workflow 1·2번처럼 경로를 얻고 `raw-common.md`, `sources/teams-digest.md`, wiki `domains.md`·`tags.md` 를 읽는다.
2. `ls "$RAW/_inbox/teams-digest/"*.md` 를 이름순(오래된 날짜부터)으로 N 개만 고른다. 없으면 건너뛴다. 모든 소스가 비었으면 "처리할 inbox 없음"으로 끝낸다.
3. 파일마다 Read 로 읽는다(수집기가 이미 마스킹한 사본이다). 결정·합의·원인 분석·레슨이 보이면 그에 맞는 `domain_hint` 하나와 `tags_hint` 몇 개를 목록에서 고른다. 잡담뿐이면 힌트 없이 둔다. 본문을 요약하거나 고치지 않는다.
4. `"<pwsh>" -NoProfile -File "<scripts>/move-inbox.ps1" -InboxFile "<RAW_WIN 기준 파일 경로>" [-DomainHint <값>] [-TagsHint "a,b"]` 를 실행한다. 스크립트가 frontmatter(source_ref, captured_at, 힌트)만 바꿔 `teams-digest/<yyyy>/<날짜>.md` 로 쓰고(있으면 `-2`) inbox 파일을 지운다(`CONSUMED=`).
   - exit 3 이고 힌트 값이 목록에 없다는 출력이면 그 힌트를 빼고 다시 실행한다. exit 2(재검사 실패)면 그 파일은 그대로 두고 규칙 이름만 보고한다. 다른 파일은 계속한다.

### 요약형 소스(mail, jira, bitbucket-pr)
소스마다 아래를 되풀이한다. `<source>` 는 소스 이름, 날짜 필드는 mail 이 `sent_at`, 나머지는 `updated_at` 이다.
1. `sources/<source>.md` 도 읽는다. `ls "$RAW/_inbox/<source>/"*.md` 를 이름순(오래된 날짜부터)으로 N 개만 고른다. 없으면 건너뛴다.
2. 파일마다 Read 로 읽는다(수집기가 마스킹한 사본이다). `source_ref`(`<source>:<키>`)와 날짜를 frontmatter 에서 가져온다. `bash "<scripts>/dedup.sh" "$RAW" "<source_ref>"` 가 exit 0 이면 쓰지 않고 5번처럼 `-Reason duplicate` 로 정리한다.
3. 소스 규칙의 템플릿으로 요약해 임시 폴더의 `draft.md` 에 Write 한다(mail: `## 요지` → `## 결정·합의` → `## 남은 일`, jira: `## 요지` → `## 원인·결정` → `## 남은 일`, bitbucket-pr: `## 요지` → `## 리뷰 논점` → `## 레슨`). 결정·원인 분석·레슨만 남기고 원문은 필요한 문장만 인용한다. 사람은 inbox 파일에 있는 가명 그대로 쓴다. 해당 내용이 없는 절은 뺀다. Workflow 5번의 제외 규칙을 따른다.
   frontmatter: `source: <source>`, `source_ref`, `captured_at`(`date +%FT%T%:z`), `title`(한국어 한 줄), 날짜 필드(`sent_at` 또는 `updated_at`), 알면 `domain_hint`·`tags_hint`, `status: raw`.
4. `"<pwsh>" -NoProfile -File "<scripts>/write-raw.ps1" -Draft "<draft.md>" -RelPath "<source>/<yyyy>/<날짜>_<english-title>.md" -Source <source> -SourceRef "<source_ref>" -Consume "<RAW_WIN 기준 inbox 파일>"` 로 쓴다. 원본은 수집기가 이미 `_original/<source>/` 에 두었으므로 `-Original` 은 주지 않는다. exit 2·3 처리는 Workflow 8번과 같다.
5. 남길 것이 없으면(알림·자동 메일, 버전 올림 PR, 결정이 없는 작업 메모처럼 결정·원인 분석·레슨이 없거나, 제외 규칙에 걸리는 내용만 있으면) 쓰지 않고 `"<pwsh>" -NoProfile -File "<scripts>/drop-inbox.ps1" -InboxFile "<RAW_WIN 기준 inbox 파일>" -Reason <no-content|excluded>` 로 inbox 파일을 정리한다(`DROPPED=`). 이것도 정상 처리다. 보고에는 이유만 쓰고 제목·본문 내용은 쓰지 않는다.

### 문서 단위(confluence)
페이지 하나에 raw 요약 하나를 두고, 페이지가 충분히 바뀌면 그 요약을 갱신한다.
1. `sources/confluence.md` 도 읽는다. `ls "$RAW/_inbox/confluence/"*.md` 를 수정 시각이 오래된 것부터 N 개 고른다. 없으면 건너뛴다.
2. 파일마다 Read 로 읽는다(마스킹한 사본이다). frontmatter 의 `source_ref`(`confluence:<키>`), `page_version`, `updated_at`, `scope`, `refresh_reason` 을 가져온다.
3. `$RAW/confluence/<키>.md` 가 있으면 Read 로 읽는다(지난 요약). 있으면 지난 요약을 바탕으로 `## 마지막 요약 이후 추가된 부분` 과 `## 본문` 을 반영해 다시 쓴다. 지금 본문에 없는 내용은 뺀다. 없으면 `## 본문` 으로 새로 요약한다.
4. 소스 규칙의 템플릿(`## 요지` 3~5줄 → `## 결정·설계` → `## 운영·절차`(있으면) → `## 레슨`(있으면))으로 임시 폴더의 `draft.md` 에 Write 한다. frontmatter: `source: confluence`, `source_ref`, `captured_at`(`date +%FT%T%:z`), `summarized_at`(같은 값), `title`(한국어 한 줄), `scope`, `page_version`, `updated_at`, 알면 `domain_hint`·`tags_hint`, `status: raw`. Workflow 5번의 제외 규칙을 따른다.
5. `"<pwsh>" -NoProfile -File "<scripts>/write-raw.ps1" -Draft "<draft.md>" -RelPath "confluence/<키>.md" -Source confluence -SourceRef "<source_ref>" -Consume "<RAW_WIN 기준 inbox 파일>" -Update` 로 쓴다. 같은 키 파일을 그 자리에서 갱신한다. exit 2·3 처리는 Workflow 8번과 같다.
6. 결정·설계·절차가 없는 작업 메모·회의록·일정표면 쓰지 않고 `drop-inbox.ps1 -Reason no-content` 로 정리한다. 이미 요약이 있는 페이지는 그 요약을 그대로 둔다.

### 실 변경 요약(jira-team)
하루치 변경을 묶은 파일이다. 대부분은 버리고 주요 변경만 남긴다.
1. `sources/<source>.md` 도 읽는다. `ls "$RAW/_inbox/<source>/"*.md` 를 이름순으로 N 개 고른다. 없으면 건너뛴다.
2. 파일마다 Read 로 읽는다(마스킹한 사본이다). `source_ref`, `window_start`, `window_end` 를 frontmatter 에서 가져온다. `dedup.sh` 가 exit 0 이면 `-Reason duplicate` 로 정리한다.
3. 항목(`### ... item:<키>`) 중 결정, 장애 원인, 설계 변경, 운영 절차 변경, 레슨이 드러난 것만 고른다. 단순 상태 이동, 일정 조율, 잡담, 담당자 변경은 고르지 않는다. 같은 일을 다룬 여러 항목은 하나로 합친다.
4. 고른 것이 있으면 소스 규칙의 템플릿(`## 주요 변경` → 항목별 `### <한국어 한 줄>` + 2~4줄 요지 + `- 근거: <묶음> item:<키>`, 선택 `## 흐름`)으로 임시 폴더의 `draft.md` 에 Write 한다. frontmatter: `source`, `source_ref`, `captured_at`(`date +%FT%T%:z`), `title`(`<Jira|Confluence> 실 주요 변경 <날짜>`), `window_start`, `window_end`, 알면 `domain_hint`·`tags_hint`, `status: raw`. Workflow 5번의 제외 규칙을 따른다.
   `"<pwsh>" -NoProfile -File "<scripts>/write-raw.ps1" -Draft "<draft.md>" -RelPath "<source>/<yyyy>/<source_ref 의 날짜 부분>.md" -Source <source> -SourceRef "<source_ref>" -Consume "<RAW_WIN 기준 inbox 파일>"` 로 쓴다. exit 2·3 처리는 Workflow 8번과 같다.
5. 고른 것이 없으면 `drop-inbox.ps1 -InboxFile "<inbox 파일>" -Reason no-content` 로 정리한다. 보고에는 고른 항목 수만 쓰고 내용은 쓰지 않는다.

### 보고
처리한 개수(소스별, 쓴 것·갱신한 것·정리한 것을 나눠서), 남은 inbox 개수, 단 힌트, 실패한 파일과 규칙 이름을 5~8줄로 보고한다.

## Workflow
`<scripts>` 는 이 스킬 Base directory 의 `scripts/` 다. 경로에 공백이 있으므로 항상 따옴표로 감싼다. `<pwsh>` 는 `resolve-paths.sh` 가 낸 `PWSH=` 경로다(PATH 에 pwsh 가 없을 수 있다). 따옴표로 감싸 쓴다.

1. 경로 확인.
   `bash "<scripts>/resolve-paths.sh"` 로 `RAW=` 와 `WIKI=` 를 얻는다(Bash 용, 공백이 있으므로 따옴표로 감싸고 eval 하지 않는다). Read 도구에는 `RAW_WIN=`, `WIKI_WIN=` 의 Windows 경로를 쓴다. 실패하면 stderr 의 이유를 알리고 멈춘다. `WIKI=` 가 없으면 `domain_hint`, `tags_hint` 를 쓰지 않는다.
2. 규칙 읽기.
   `$RAW/_schema/raw-common.md`, `$RAW/_schema/masking.md`, `$RAW/_schema/sources/<source>.md` 를 Read 로 읽는다. 세션의 규칙 파일은 `claude-session.md` 다. 규칙 파일이 없으면 "규칙 파일 추가 필요"라고 알리고 멈춘다. `WIKI=` 가 있으면 `$WIKI/schema/domains.md`, `$WIKI/schema/tags.md` 도 읽는다. `domain_hint`, `tags_hint` 에는 이 두 목록의 값만 쓴다(맞는 값이 없으면 그 필드를 뺀다).
3. 중복 확인.
   소스 규칙의 중복 키로 `source_ref` 를 정한다(session 은 `session:<세션 식별자>`, web 은 `web:<정규화한 URL>`, note 는 `note:<yyyy-MM-dd>_<본문 sha256 앞 8자>`). `bash "<scripts>/dedup.sh" "$RAW" "<source_ref>"` 가 exit 0 이면 `DUP=` 경로만 알린다. 세션은 소스 규칙대로 그 파일 이후의 추가분만 다룬다. 추가분이 없으면 멈춘다.
4. 추출.
   소스 규칙의 "남기는 기준"을 통과한 것만 남긴다. 하나도 없으면 "남길 것 없음 — 저장하지 않음" 한 줄로 끝낸다. 이것도 정상 결과다.
   - web: WebFetch 로 페이지를 읽고 원문을 복사하지 않고 직접 요약한다(인용은 한 문장 이내).
   - note: 본문은 바꾸지 않는다. frontmatter 만 공통 형식으로 맞춘다.
     - `note/inbox/` 의 파일은 Read 로 직접 읽지 않는다. 먼저 `"<pwsh>" -NoProfile -File "<scripts>/mask.ps1" -Path "<inbox 파일>" -OutPath "<임시 폴더>/masked.md"` 로 마스킹하고 `masked.md` 만 읽는다(exit 2 면 그 파일은 건너뛰고 규칙 이름만 알린다). `source_ref` 의 해시는 `sha256sum "<inbox 파일>" | cut -c1-8` 로 원본에서 구한다.
     - 인수로 받은 메모는 그 본문 그대로 임시 폴더의 `original.md` 에 Write 한다(8번의 `-Original` 로 보관한다).
5. 제외.
   `raw-common.md` 의 제외 규칙(자격증명, 보안 취약점 상세, 매출·비용, 개인 평가·인사·갈등, 고객 데이터)에 해당하는 부분을 빼거나 일반화한다. 빼고 남는 것이 없으면 4번처럼 끝낸다. 금액·일정처럼 정규식이 못 잡는 맥락은 `masking.md` 의 LLM 판정 기준대로 직접 바꾼다.
6. 날짜.
   session 은 `bash "<scripts>/session-dates.sh" "${CLAUDE_SESSION_ID}"` 의 `START=`, `END=` 를 쓰고, 실패하면(exit 1) `date +%F` 를 쓴다. 다른 소스는 `date +%F` 다. 파일 이름의 날짜는 END(작업한 날짜)다.
7. 초안 쓰기.
   `cygpath -w "$(mktemp -d)"` 로 임시 폴더를 만들고 그 안에 `draft.md` 를 Write 한다. raw 폴더 안에 초안을 쓰지 않는다.
   frontmatter 는 공통 필드(`source`, `source_ref`, `captured_at`(`date +%FT%T%:z` 의 출력. Git Bash 에서 `TZ=Asia/Seoul` 은 동작하지 않으므로 붙이지 않는다), `title`, 알면 `domain_hint`·`tags_hint`, `status: raw`)와 소스 규칙의 추가 필드다. session 은 `project`, `session_start`, `session_end` 를 넣는다. 본문은 소스 규칙의 템플릿을 그대로 따른다.
8. 마스킹하고 raw 에 쓰기.
   ```
   "<pwsh>" -NoProfile -File "<scripts>/write-raw.ps1" -Draft "<draft.md>" -RelPath "<소스 규칙의 상대 경로>" -Source <source> -SourceRef "<source_ref>" [-Original "<원본>"] [-People "<이름1>" "<이름2>"]
   ```
   - `-People` 에는 초안에 남은 사람 이름의 원래 표기를 모두 준다. 알면 `이름(English)(id)` 전체 표기로 준다. 스크립트가 고정 가명(`id(해시4)`)으로 바꾼다.
   - exit 2(재검사 실패)면 출력된 규칙 이름과 줄 번호로 초안의 그 부분을 빼거나 일반화하고 다시 실행한다. 두 번 실패하면 쓰지 않고 멈춰서 규칙 이름만 알린다. exit 3 은 인수 오류이거나 `domain_hint`·`tags_hint` 가 wiki 목록에 없는 경우다. 출력된 값을 목록의 값으로 바꾸거나 빼고 다시 실행한다.
   - 성공하면 `WROTE=` 가 raw 상대 경로다. 임시 폴더를 지운다.
   - 원본은 지우지 않고 `-Original` 로 보관한다. 쓰기가 성공한 뒤 스크립트가 `_original/<source>/<yyyy>/` 로 옮기거나(raw 안의 inbox 파일) 복사하고 `ORIGINAL=` 을 출력한다. 원본을 직접 지우거나 옮기지 않는다. 소스별 원본:
     - session: 세션 기록 jsonl. `ls "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"${CLAUDE_SESSION_ID}".jsonl` 로 찾아 `cygpath -w` 경로를 준다(스크립트가 gzip 으로 압축한다). 찾지 못하면 `-Original` 없이 쓰고 보고에 "원본 없음"을 적는다.
     - note: inbox 파일 또는 임시 폴더의 `original.md`.
     - web: `curl -sL --max-time 30 "<URL>" -o "<임시 폴더>/page.html"` 로 받은 HTML(Read 로 읽지 않는다). 실패하면 `-Original` 없이 쓰고 보고에 "원본 없음"을 적는다.
9. 보고.
   저장한 raw 상대 경로와 한 줄 요약, 마스킹 개수를 3~5줄로 알린다.

## 세션 식별자
- Claude Code: `${CLAUDE_SESSION_ID}`. 값이 치환되지 않고 `${` 로 보이면 `<프로젝트 폴더명> <yyyy-MM-dd>` 를 쓴다.
- 채팅: 채팅 제목과 날짜. URL 을 알면 URL 을 쓴다.

## 규칙
- raw 에는 `write-raw.ps1` 로만 쓴다. Write 로 raw 에 직접 쓰지 않는다. `_schema/` 와 다른 파일은 고치지 않는다.
- `$RAW/_schema/mask-terms.txt`, `$RAW/_state/people.tsv`, `people.salt`, `teams-users.tsv` 와 `_original/` 의 원본은 읽지 않는다(원래 값이 들어 있다). 스크립트만 읽는다.
- 원래 값(이름, 호스트, URL)을 보고에 쓰지 않는다. 이슈 키·페이지 id 같은 원천 식별자는 `masking.md` 가 마스킹하지 않으면 써도 된다.
- 대화에서 확인되지 않은 것은 추측해서 쓰지 않는다. 근거가 없으면 (미검증) 으로 표시하거나 뺀다.
- 커밋·푸시는 하지 않는다(raw 는 git 이 아니다).
