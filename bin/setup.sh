#!/usr/bin/env bash
#
# Generates the TLS certificate this stack needs for HTTPS. It is git-ignored
# and must never be committed:
#
#   services/nginx/certs/homeland.local.{crt,key}  TLS cert, signed by mkcert's local CA
#
# Usage:  ./bin/setup.sh            create the certificate if it is missing
#         ./bin/setup.sh --force    regenerate it
#
# Requires mkcert (https://github.com/FiloSottile/mkcert): brew install mkcert
# mkcert keeps its CA key in your user profile (mkcert -CAROOT), outside this repo.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CERT_DIR="$ROOT/services/nginx/certs"
DOMAINS=(homeland.local "*.homeland.local")
FORCE=false
[[ "${1:-}" == "--force" ]] && FORCE=true

# --- TLS certificate ------------------------------------------------------- #
if $FORCE || [[ ! -f "$CERT_DIR/homeland.local.crt" || ! -f "$CERT_DIR/homeland.local.key" ]]; then
    if ! command -v mkcert >/dev/null; then
        echo "mkcert is not installed. Run: brew install mkcert" >&2
        exit 1
    fi
    # Adds mkcert's CA to the system and browser trust stores (asks for your password once).
    mkcert -install
    mkcert -cert-file "$CERT_DIR/homeland.local.crt" \
           -key-file "$CERT_DIR/homeland.local.key" \
           "${DOMAINS[@]}"
else
    echo "TLS certificate exists, skipping (use --force to regenerate)"
fi
