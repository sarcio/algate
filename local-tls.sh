#!/bin/bash
# Codex(ChatGPT 로그인)는 ChatGPT 백엔드가 HTTPS가 아니면 거부한다("workspace backend must use an HTTPS origin").
# 그래서 프록시를 TLS로 띄워야 하고, Codex에는 그 인증서를 신뢰시켜야 한다. 이 스크립트가 둘 다 준비한다.
#
#   ./local-tls.sh            → ~/.algate/{ca.crt,proxy.crt,proxy.key,codex-ca-bundle.pem}
#
# 그 뒤:
#   ALGATE_TLS_CERT=~/.algate/proxy.crt ALGATE_TLS_KEY=~/.algate/proxy.key  (프록시)
#   CODEX_CA_CERTIFICATE=~/.algate/codex-ca-bundle.pem                                          (Codex 실행 환경)
#
# Codex는 CODEX_CA_CERTIFICATE가 설정되면 내장 루트 CA를 끄고 그 파일만 믿는다. 그래서 자체 인증서 하나만 넣으면
# auth.openai.com, 플러그인 등 다른 HTTPS가 전부 깨진다. 시스템 루트 번들을 뒤에 이어 붙이는 이유.
set -e
DIR="${ALGATE_TLS_DIR:-$HOME/.algate}"
mkdir -p "$DIR"
chmod 700 "$DIR"

# rustls(webpki)는 자체서명 leaf를 트러스트 앵커로 받지 않는다("unknown certificate"). 로컬 CA → leaf 구조로 만든다.
if [ ! -f "$DIR/ca.crt" ]; then
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 3650 \
    -subj "/CN=algate local CA" \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -keyout "$DIR/ca.key" -out "$DIR/ca.crt" 2>/dev/null
  chmod 600 "$DIR/ca.key"
  echo "로컬 CA 생성: $DIR/ca.crt"
fi
if [ ! -f "$DIR/proxy.crt" ]; then
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
    -subj "/CN=localhost" -keyout "$DIR/proxy.key" -out "$DIR/proxy.csr" 2>/dev/null
  openssl x509 -req -in "$DIR/proxy.csr" -CA "$DIR/ca.crt" -CAkey "$DIR/ca.key" -CAcreateserial -days 3650 \
    -extfile <(printf "subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\nkeyUsage=critical,digitalSignature\nbasicConstraints=CA:FALSE\n") \
    -out "$DIR/proxy.crt" 2>/dev/null
  rm -f "$DIR/proxy.csr" "$DIR/ca.srl"
  chmod 600 "$DIR/proxy.key"
  echo "서버 인증서 생성: $DIR/proxy.crt (localhost, 127.0.0.1, CA 서명, 10년)"
else
  echo "인증서 있음: $DIR/proxy.crt"
fi

ROOTS=""
for f in /etc/ssl/cert.pem /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt; do
  if [ -f "$f" ]; then ROOTS="$f"; break; fi
done
if [ -z "$ROOTS" ]; then
  echo "시스템 루트 CA 번들을 못 찾음. codex-ca-bundle.pem은 프록시 인증서만 담김 — Codex의 다른 HTTPS가 깨질 수 있음" >&2
  cat "$DIR/ca.crt" > "$DIR/codex-ca-bundle.pem"
else
  cat "$DIR/ca.crt" "$ROOTS" > "$DIR/codex-ca-bundle.pem"
fi
echo "Codex CA 번들: $DIR/codex-ca-bundle.pem (로컬 CA + $ROOTS)"
echo ""
echo "프록시:  ALGATE_TLS_CERT=$DIR/proxy.crt ALGATE_TLS_KEY=$DIR/proxy.key ./algate-<os>-<arch>"
echo "키체인:  sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain $DIR/ca.crt   (Codex TUI는 native TLS)"
echo "Codex:   export CODEX_CA_CERTIFICATE=$DIR/codex-ca-bundle.pem"
echo "         ~/.codex/config.toml →  chatgpt_base_url = \"https://localhost:6610/chatgpt/backend-api\""
