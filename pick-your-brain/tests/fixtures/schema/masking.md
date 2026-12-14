# 테스트용 마스킹 규칙(합성)

실제 규칙 파일(raw `_schema/masking.md`)과 표 형식이 같다. 사내 도메인 대신 `example.corp`, `corp.example`을 쓴다.

## 1. 정규식 규칙(스크립트)
| 이름 | 동작 | 치환 | 정규식(.NET·PCRE 공통) |
|---|---|---|---|
| credential_kv | drop-line | | `(?i)\b(password\|passwd\|pwd\|secret\|token\|api[_-]?key\|access[_-]?key\|client[_-]?secret)\b\s*[:=]\s*\S+` |
| bearer | drop-line | | `(?i)\b(bearer\|basic)\s+[A-Za-z0-9\-._~+/]{16,}=*` |
| private_key | drop-line | | `-----BEGIN [A-Z ]*PRIVATE KEY-----` |
| internal_url | replace | `<INTERNAL_URL>` | `(?i)https?://[^\s"'<>()\[\]]*(example\.corp\|corp\.example)\b[^\s"'<>()\[\]]*` |
| tenant_url | replace | `<INTERNAL_URL>` | `(?i)https?://[^\s"'<>()\[\]]*(sharepoint\.com\|teams\.microsoft\.com\|graph\.microsoft\.com\|teams\.cloud\.microsoft)[^\s"'<>()\[\]]*` |
| email | replace | `<EMAIL>` | `[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}` |
| internal_host | replace | `<HOST>` | `(?i)\b[a-z0-9-]+(\.[a-z0-9-]+)*\.(example\.corp\|corp\.example)\b` |
| ip | replace | `<IP>` | `\b(25[0-5]\|2[0-4]\d\|1?\d?\d)(\.(25[0-5]\|2[0-4]\d\|1?\d?\d)){3}(:\d{2,5})?\b` |
| windows_user | replace | `C:\Users\<ACCOUNT>` | `(?i)C:\\Users\\[^\\\s"'<]+` |
| issue_key | replace | `<ISSUE>` | `\b[A-Z][A-Z0-9]{1,9}-\d{1,6}\b` |
| amount | replace | `<AMOUNT>` | `(\d[\d,.]*\s?(억\|만\s?원\|천\s?원\|원\|달러\|USD\|KRW))\|([$₩]\s?\d{2,}[\d,.]*)` |

### issue_key 예외
다음은 이슈 키 모양이지만 남긴다: `UTF-8`, `UTF-16`, `SHA-1`, `SHA-256`, `SHA-512`, `ISO-8601`, `RFC-\d+`, `PEP-\d+`, `JSR-\d+`, `JDK-\d+`, `CVE-\d+`, `X-\d+`, `GMT-\d+`, `UTC-\d+`.

## 2. 용어 목록(스크립트)
