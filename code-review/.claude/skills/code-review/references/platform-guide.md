# 플랫폼 리뷰 가이드 (템플릿)

PROFILE 이 `platform` 또는 `shared-lib` 일 때 code-review-platform 이 읽는다.

조직 고유의 내용은 이 저장소에 두지 않는다. 이 파일을 복사해 채우고, 아래 설정 파일로 가리킨다.

## 설정 파일
`~/.claude/code-review.conf` (또는 환경변수 `CODE_REVIEW_PLATFORM_CONF` 가 가리키는 파일). 없는 키는 판정에 쓰지 않는다.

    PLATFORM_DEP_RE=acme-(core|common)
    SHARED_LIB_NAME_RE=rootProject\.name *= *['"]acme-(core|common)
    PY_PLATFORM_PKG_RE=acme-client-python
    PLATFORM_GUIDE=/path/to/your/platform-guide.md

## 공통 라이브러리 재사용
- 점검: 공통 라이브러리가 제공하는 기능(작업 흐름, 재시도, 설정, 보안, 로깅)을 서비스가 직접 다시 구현하지 않았는가
- 점검: 공통 라이브러리 버전이 다른 서비스와 크게 벌어지지 않았는가

## 서비스 간 연동
- 점검: 다른 서비스가 쓰기 좋은 인터페이스인가 (하위호환, 명확한 계약)

## 내결함성·고가용성 (원칙 4)
- 점검: 단일 장애점이 생기지 않는가 (단일 인스턴스, 로컬 상태, 고정 호스트)
- 점검: 외부 호출에 타임아웃, 재시도, 실패 시 동작이 정의되어 있는가
- 점검: 재시작·중복 실행에도 결과가 같은가 (멱등성)
- 점검: 수평 확장 시 공유 상태나 순서 의존이 문제가 되지 않는가

## 보안
- 점검: 인증·인가 누락, 민감정보 로그·설정 노출, 시크릿 하드코딩

## shared-lib 프로파일 추가 점검
- 점검: 공개 API 변경이 하위호환되는가. 깨지면 버전 정책에 맞게 올렸는가
- 점검: DEPENDENTS 에 나온 서비스 중 이 변경으로 영향받는 곳이 있는가
