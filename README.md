# algate

AI LLM gate (v0.2.0)

Claude Code, Codex CLI, LLM SDK가 쓰는 토큰과 비용을 내 컴퓨터에서 집계해 보여주는 프록시입니다. 클라이언트의 base URL만 algate로 바꾸면 되고, 요청, 응답, 인증 헤더는 그대로 통과합니다. 이 저장소에는 실행 파일만 있습니다.

```
Claude Code --> algate (127.0.0.1:6610) --> api.anthropic.com
                  |
                  +-- 호출마다 기록 1줄 (~/.algate/data/)
                  +-- 대시보드 http://127.0.0.1:6610/
```

호출을 막거나 바꾸지 않으며 키 관리, 라우팅, 속도 제한 기능은 없습니다. 사용량 기록은 기본적으로 로컬 디스크에만 저장하고, `-export-url`을 지정하면 수집 서버로도 전송합니다. 바이너리 하나로 실행하며 별도 DB는 필요하지 않습니다.

## 요구사항
- macOS, Linux, Windows (64비트). 런타임이나 DB 같은 별도 설치는 필요하지 않습니다.

## 설치
자기 환경에 맞는 파일을 받습니다.

| 환경 | 파일 |
|---|---|
| macOS (Apple Silicon) | `algate-darwin-arm64` |
| macOS (Intel) | `algate-darwin-amd64` |
| Linux x86_64 | `algate-linux-amd64` |
| Linux ARM64 | `algate-linux-arm64` |
| Windows x86_64 | `algate-windows-amd64.exe` |

```
curl -LO https://raw.githubusercontent.com/sarcio/algate/main/algate-darwin-arm64
curl -LO https://raw.githubusercontent.com/sarcio/algate/main/SHA256SUMS
shasum -a 256 -c SHA256SUMS --ignore-missing     # Linux는 sha256sum -c SHA256SUMS --ignore-missing
chmod +x algate-darwin-arm64
./algate-darwin-arm64
```
macOS에서 브라우저로 받은 파일이 "확인되지 않은 개발자" 경고로 막히면 `xattr -d com.apple.quarantine algate-darwin-arm64`를 한 번 실행합니다.

실행하면 `http://127.0.0.1:6610/`에 대시보드가 뜹니다. 아직 호출이 없으면 설정 방법을 보여줍니다.

## 클라이언트 설정

### Claude Code
한 번만 시험하려면:
```
ANTHROPIC_BASE_URL=http://127.0.0.1:6610/anthropic claude
```
계속 쓰려면 `~/.claude/settings.json`에:
```json
{ "env": { "ANTHROPIC_BASE_URL": "http://127.0.0.1:6610/anthropic" } }
```
구독 로그인과 API 키 방식 모두 그대로 동작합니다. algate를 끄면 Claude Code가 API에 닿지 못하므로, 그만 쓸 때는 이 설정을 지웁니다.

### Anthropic SDK
```
export ANTHROPIC_BASE_URL=http://127.0.0.1:6610/anthropic
```

### OpenAI SDK, Codex CLI (API 키)
base URL을 `http://127.0.0.1:6610/openai/v1`로 지정합니다. Codex는 `~/.codex/config.toml`에:
```toml
model_provider = "algate"

[model_providers.algate]
name = "OpenAI via algate"
base_url = "http://127.0.0.1:6610/openai/v1"
env_key = "OPENAI_API_KEY"
```

### Codex CLI (ChatGPT 로그인)
Codex는 ChatGPT 백엔드 주소가 HTTPS가 아니면 거부하므로 algate를 TLS로 띄워야 합니다.

```
./local-tls.sh      # ~/.algate/ 에 로컬 CA, 서버 인증서, Codex용 CA 번들 생성 (1회)
ALGATE_TLS_CERT=~/.algate/proxy.crt ALGATE_TLS_KEY=~/.algate/proxy.key ./algate-darwin-arm64
```
`~/.codex/config.toml` 맨 위(첫 `[...]` 헤더보다 앞)에:
```toml
chatgpt_base_url = "https://localhost:6610/chatgpt/backend-api"
```
Codex를 실행하는 셸에 `CODEX_CA_CERTIFICATE=~/.algate/codex-ca-bundle.pem`을 지정합니다. macOS에서 Codex TUI는 키체인을 보므로 로컬 CA를 신뢰 등록해야 합니다(1회, 관리자 비밀번호 필요).
```
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ~/.algate/ca.crt
```
- TLS를 켜면 대시보드와 다른 클라이언트의 주소도 `https://localhost:6610/...`이 됩니다. Claude Code는 `NODE_EXTRA_CA_CERTS=~/.algate/ca.crt`가 추가로 필요합니다.
- `chatgpt_base_url`은 명령행 `-c` 옵션이 아니라 설정 파일에 써야 모델 호출에 적용됩니다.
- Codex를 쓰지 않으면 TLS 없이 두는 편이 간단합니다.

### 앱 이름 붙이기
앱 이름은 User-Agent로 자동 판별합니다(`claude-code`, `codex`, `anthropic-sdk`, `openai-sdk`). 직접 정하려면 요청에 `X-Algate-App`, `X-Algate-Feature` 헤더를 붙입니다. 이 헤더는 공급자에게 전달되지 않습니다.

## 대시보드
- 기간: 24시간, 7일, 30일. 10초마다 갱신
- 요약: 추정 비용, 호출 수, 토큰(캐시 적중률 포함), 에러율, 평균 지연과 첫 토큰 시간
- 차트: 모델별 비용, 토큰, 호출 수
- 표: 모델별, 앱별, 토큰 구성, 최근 호출 50건

## 옵션
| 옵션 | 환경변수 | 기본값 | 설명 |
|---|---|---|---|
| `-listen` | `ALGATE_LISTEN` | `127.0.0.1:6610` | 수신 주소 |
| `-data-dir` | `ALGATE_DATA_DIR` | `~/.algate/data` | 기록 디렉터리. `off`면 메모리에만 두고 재시작하면 사라집니다 |
| `-retain-days` | `ALGATE_RETAIN_DAYS` | `90` | 기록 보관 일수 |
| `-pricing` | `ALGATE_PRICING` | (없음) | 단가 덮어쓰기 JSON 파일 |
| `-log-prompts` | `ALGATE_LOG_PROMPTS` | off | 프롬프트와 응답 본문을 기록 파일에 저장(각 8KB까지) |
| `-feature` | `ALGATE_FEATURE` | 호스트명 | 모든 기록에 붙는 태그 |
| `-app` | `ALGATE_APP` | `llm-proxy` | 자동 판별이 안 된 클라이언트의 앱 이름 |
| `-default-route` | `ALGATE_DEFAULT_ROUTE` | (없음) | 경로 접두어 없이 온 요청을 보낼 공급자(`anthropic`, `openai`, `chatgpt`) |
| `-tls-cert`, `-tls-key` | `ALGATE_TLS_CERT`, `ALGATE_TLS_KEY` | (없음) | 둘 다 지정하면 HTTPS로 수신 |
| `-upstream-anthropic` 등 | `ALGATE_UPSTREAM_ANTHROPIC` 등 | 공식 주소 | 상류 주소 교체(사내 게이트웨이, 테스트) |
| `-export-url`, `-export-token` | `ALGATE_EXPORT_URL`, `ALGATE_EXPORT_TOKEN` | (없음) | 기록을 중앙 수집 서버로도 전송(`POST <url>/ingest/llm`). 지정하지 않으면 아무 데도 보내지 않습니다 |
| `-v` | `ALGATE_VERBOSE` | off | 기록하지 않고 통과시킨 요청도 로그에 출력 |
| `-version` | | | 버전 출력 |

## 기록하는 것
호출 1건마다 한 줄씩 `~/.algate/data/calls-YYYY-MM-DD.jsonl`에 남깁니다(UTC 날짜 기준).

```json
{"timestamp":"2026-11-30T10:07:13Z","provider":"anthropic","model":"claude-sonnet-5-5","app":"claude-code","feature":"my-host","source":"proxy","prompt_tokens":3436,"completion_tokens":2336,"total_tokens":5772,"cache_read_tokens":16226,"cache_write_tokens":1828,"latency_ms":38807,"ttft_ms":503,"status_code":200,"cost_usd":0.038,"streaming":true}
```
에러가 나면 `error`, `error_code`가, 모델이 툴을 부르면 `tool_calls`(이름과 ID)가 붙습니다. 1시간 캐시에 쓴 토큰이 있으면 `cache_write_1h_tokens`가, fast mode나 미국 한정 추론이면 `speed`, `inference_geo`가 붙습니다. JSONL이라 `jq` 등으로 직접 집계할 수 있습니다.

| 경로 | 형식 |
|---|---|
| `/v1/messages` | Anthropic Messages (JSON, SSE) |
| `/v1/chat/completions` | OpenAI Chat Completions (JSON, SSE) |
| `/v1/responses`, `/codex/responses` | OpenAI Responses (JSON, SSE, 웹소켓) |

그 밖의 경로(`count_tokens`, `models` 등)는 기록 없이 통과합니다. 스트림이 완료 전에 끊기면 `stream_aborted`로 남습니다.

## 보안과 개인정보
- API 키와 인증 헤더는 저장하지 않습니다. 공급자에게 전달만 하고, 기록 파일과 로그 어디에도 남기지 않습니다.
- 프롬프트와 응답 본문은 기본적으로 저장하지 않습니다. `-log-prompts`를 켠 경우에만 기록 파일에 들어가며, 그때도 대시보드와 API로는 내보내지 않습니다.
- 기록 파일은 본인만 읽을 수 있게 만듭니다(디렉터리 0700, 파일 0600).
- 기본 수신 주소는 localhost입니다. 대시보드에는 인증이 없으므로 `-listen 0.0.0.0:6610`처럼 외부에 열면 같은 네트워크의 누구나 사용량을 볼 수 있습니다. 신뢰할 수 있는 네트워크에서만 여세요.
- algate는 API 키가 지나가는 경로입니다. 받은 파일은 `SHA256SUMS`로 확인하고 쓰세요.

## 단가와 비용
비용은 내장 단가표(1M 토큰당 USD)로 계산한 **추정치**입니다. 단가표는 Anthropic과 OpenAI의 공식 가격표 가운데 표준(Standard) 단가를 따르며, 기준일은 대시보드 아래와 `GET /stats`의 `prices_as_of`에 나옵니다(v0.2.0은 2026-11-30).

반영하는 것:
- 입력, 출력, 캐시 읽기, 캐시 쓰기 단가. Anthropic의 캐시 쓰기는 5분과 1시간을 구분합니다.
- 프롬프트 길이에 따른 단가. Claude Haiku 5.5는 100K 토큰 초과, OpenAI 주력 모델은 272K 토큰 초과 요청에 높은 단가를 적용합니다.
- Anthropic fast mode(2배)와 미국 한정 추론(1.1배)

반영하지 않는 것:
- OpenAI의 Fast mode, Flex, Batch 요금과 지역 처리 할증, 캐시 쓰기 요금
- Amazon Bedrock, Vertex AI 등 클라우드 사업자의 자체 단가, 개별 계약 할인
- 웹 검색 같은 서버 툴의 건당 요금

참고:
- Claude 구독이나 ChatGPT 구독으로 쓴 호출은 토큰당 과금이 아니므로 "API로 썼다면" 기준의 환산값입니다.
- 단가표에 없는 모델은 비용이 0으로 잡히고 대시보드에 "단가 없음"으로 표시됩니다. 새 모델이 같은 계열의 옛 단가를 물려받지 않습니다.
- 이미 기록된 호출의 비용은 다시 계산하지 않습니다.

단가를 추가하거나 바꾸려면 JSON 파일을 만들어 `-pricing`으로 지정합니다. 키는 `공급자:모델 이름`이고 내장 단가표보다 먼저 적용됩니다.

```json
{
  "anthropic:opus-6": { "in": 4.0, "out": 20.0, "cache_read": 0.2, "cache_write": 5.0, "cache_write_1h": 8.0 },
  "openai:gpt-7-sol": { "in": 3.0, "out": 15.0, "cache_read": 0.3,
                        "long_over": 272000, "long": { "in": 6.0, "out": 22.5, "cache_read": 0.6 } }
}
```
- 모델 이름은 모델 ID 안에 들어 있으면 맞는 것으로 봅니다. 다만 뒤에 버전 숫자가 더 이어지면 다른 모델로 봅니다(`opus-6`은 `claude-opus-6-20270101`에 맞고 `claude-opus-6-5`에는 맞지 않음).
- `cache_read`, `cache_write`, `cache_write_1h`를 생략하면 Anthropic은 입력 단가의 0.1배, 1.25배, 2배로, 그 밖에는 캐시 읽기를 입력 단가로 계산합니다.
- `long_over`는 프롬프트 토큰 수(캐시 포함) 기준이고, 넘으면 `long`의 단가를 씁니다.

## 그 밖의 주소
| 주소 | 내용 |
|---|---|
| `GET /` | 대시보드 |
| `GET /api/usage?hours=24` | 시간 단위 집계와 최근 호출(JSON) |
| `GET /stats` | 버전, 가동 시간, 호출 수, 기록 상태, 마지막 호출 |
| `GET /healthz` | 상태 확인 |

## 주의
- 사용량을 읽으려고 공급자에게 압축 없는 응답을 요청합니다(`Accept-Encoding` 제거).
- 요청 본문은 모델명을 읽기 위해 128MB까지 메모리에 올립니다. 그보다 크면 413으로 거부합니다.
- algate가 꺼져 있으면 base URL을 바꿔 둔 클라이언트는 호출에 실패합니다.

## 버전
| 버전 | 날짜 | 내용 |
|---|---|---|
| v0.2.0 | 2026-11-30 | 단가표를 공식 가격표와 다시 맞춤, 1시간 캐시 쓰기, 긴 프롬프트 단가, fast mode와 미국 한정 추론 반영 |
| v0.1.0 | 2026-11-30 | 최초 배포 |

변경 내역은 [RELEASE_NOTES.md](RELEASE_NOTES.md)에 있습니다. 이전 버전의 실행 파일은 같은 이름의 태그(`v0.1.0` 등)에 있습니다.
