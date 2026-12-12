#!/usr/bin/env bash
#
# Generates the machine-local secrets this stack needs. They are git-ignored
# and must never be committed:
#
#   services/nginx/certs/homeland.local.{crt,key}  TLS cert, signed by mkcert's local CA
#   services/php/ssh/id_rsa{,.pub}                  SSH key for the nanobash-php-1 container (port 2222)
#
# Usage:  ./bin/setup.sh            create whatever is missing
#         ./bin/setup.sh --force    regenerate everything
#
# Requires mkcert (https://github.com/FiloSottile/mkcert): brew install mkcert
# mkcert keeps its CA key in your user profile (mkcert -CAROOT), outside this repo.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CERT_DIR="$ROOT/services/nginx/certs"
SSH_DIR="$ROOT/services/php/ssh"
DOMAINS=(homeland.local "*.homeland.local")
FORCE=false
[[ "${1:-}" == "--force" ]] && FORCE=true

# --- SSH key for the nanobash-php-1 container ------------------------------ #
if $FORCE || [[ ! -f "$SSH_DIR/id_rsa" ]]; then
    rm -f "$SSH_DIR/id_rsa" "$SSH_DIR/id_rsa.pub"
    ssh-keygen -q -t rsa -b 4096 -N "" -C "nanobash-php-container" -f "$SSH_DIR/id_rsa"
    echo "SSH key created. Rebuild the nanobash-php image: docker compose build php"
else
    echo "SSH key exists, skipping (use --force to regenerate)"
fi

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
