#!/usr/bin/env bash
#
# Builds and starts the whole stack in a separate Compose project, checks that
# it works end to end, then removes it again. Used by CI; runs locally too.
#
# Usage:  ./bin/smoke-test.sh                    default PHP_EXTENSIONS from .env.example
#         ./bin/smoke-test.sh --all-extensions   every extension listed in .env.example
#
# Requires ./bin/setup.sh to have run (TLS certificate). The test stack uses
# its own host ports (18080, 18443, 13306, 15432, 16379), so it does not clash
# with your own stack or anything else listening on the standard ports.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_EXAMPLE="$ROOT/.env.example"
PROJECT="nanobash-smoke"
HOST="homeland.local"
HTTP_PORT=18080
HTTPS_PORT=18443

# --- Which extensions to install ------------------------------------------- #
default_extensions() {
    sed -nE 's/^PHP_EXTENSIONS="(.*)"$/\1/p' "$ENV_EXAMPLE"
}

# Every name in the "Supported extensions" comment block of .env.example.
all_extensions() {
    sed -n '/^# Supported extensions:/,/^PHP_EXTENSIONS=/p' "$ENV_EXAMPLE" |
        grep -v -e '^# Supported extensions:' -e '^PHP_EXTENSIONS=' |
        sed -E 's/^#//; s/Enabled by default|Common, optional|Other//' |
        tr -s ' \n' '  ' | sed -E 's/^ +| +$//g'
}

case "${1:-}" in
    "")               EXTENSIONS="$(default_extensions)" ;;
    --all-extensions) EXTENSIONS="$(all_extensions)" ;;
    *)                echo "Unknown option: $1" >&2; exit 2 ;;
esac
[[ -n "$EXTENSIONS" ]] || { echo "Could not read extensions from .env.example" >&2; exit 2; }

[[ -f "$ROOT/services/nginx/certs/homeland.local.crt" ]] ||
    { echo "Missing TLS certificate: run ./bin/setup.sh first" >&2; exit 2; }
CA="$(mkcert -CAROOT)/rootCA.pem"

# --- Isolated test setup --------------------------------------------------- #
WORK="$(mktemp -d)"
mkdir -p "$WORK/webroot/html"

cat > "$WORK/webroot/html/index.php" <<'PHP'
<?php
header('Content-Type: text/plain');
$check = function (string $name, callable $probe) {
    try { $result = $probe(); echo "ok   $name $result\n"; }
    catch (Throwable $e) { echo "FAIL $name ", $e->getMessage(), "\n"; }
};
$check('php', fn () => PHP_VERSION);
$check('mysql', fn () => (new PDO('mysql:host=mysql', 'root', 'root'))->query('select version()')->fetchColumn());
$check('postgres', fn () => (new PDO('pgsql:host=postgres', 'postgres', 'postgres'))->query('show server_version')->fetchColumn());
$check('redis', function () { $r = new Redis(); $r->connect('redis'); return $r->info()['redis_version']; });
PHP

cat > "$WORK/.env" <<EOF
WEB_ROOT=$WORK/webroot
DOCKER_NGINX_DEFAULT=ssl.default.conf
DOCKER_NGINX_LARAVEL=ssl.laravel.conf
DOCKER_NGINX_SYMFONY=ssl.symfony.conf
DOCKER_NGINX_HTTP_PORT=$HTTP_PORT
DOCKER_NGINX_HTTPS_PORT=$HTTPS_PORT
DOCKER_MYSQL_PORT=13306
DOCKER_POSTGRES_PORT=15432
DOCKER_REDIS_PORT=16379
PHP_EXTENSIONS="$EXTENSIONS"
EOF

compose() { docker compose --project-directory "$ROOT" -p "$PROJECT" --env-file "$WORK/.env" "$@"; }

FAILED=0
fail() { echo "  FAIL: $*"; FAILED=1; }
pass() { echo "  ok:   $*"; }

cleanup() {
    status=$?
    if [[ $status -ne 0 || $FAILED -ne 0 ]]; then
        echo "--- Container logs ---"
        compose logs --tail 40 || true
    fi
    # --rmi local removes the images this project built (php, nginx, redis);
    # the shared mysql and postgres images and Docker's build cache stay.
    compose down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
    rm -rf "$WORK"
}
trap cleanup EXIT

# --- Build and start ------------------------------------------------------- #
echo "Extensions: $EXTENSIONS"
echo "Building and starting the stack..."
compose up -d --build --wait

# --- Checks ---------------------------------------------------------------- #
echo "Checks:"

# php-fpm needs a moment after its container starts.
body=""
for _ in $(seq 1 30); do
    body="$(curl -fsS --cacert "$CA" --resolve "$HOST:$HTTPS_PORT:127.0.0.1" "https://$HOST:$HTTPS_PORT/" 2>/dev/null)" && break
    sleep 2
done
if [[ -z "$body" ]]; then
    fail "no response from https://$HOST:$HTTPS_PORT/"
else
    pass "HTTPS with the mkcert certificate"
    while read -r state name version; do
        if [[ "$state" == ok ]]; then pass "$name $version"; else fail "$name $version"; fi
    done <<< "$body"
fi

redirect="$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --resolve "$HOST:$HTTP_PORT:127.0.0.1" "http://$HOST:$HTTP_PORT/")"
if [[ "$redirect" == "301 https://$HOST/" ]]; then pass "HTTP redirects to HTTPS"; else fail "HTTP redirect: $redirect"; fi

http_version="$(curl -s -o /dev/null -w '%{http_version}' --cacert "$CA" --resolve "$HOST:$HTTPS_PORT:127.0.0.1" "https://$HOST:$HTTPS_PORT/")"
if [[ "$http_version" == 2 ]]; then pass "HTTP/2"; else fail "HTTP version: $http_version"; fi

nginx_test="$(compose exec -T nginx nginx -t 2>&1)" || true
if grep -q 'test is successful' <<< "$nginx_test" && ! grep -qi 'warn' <<< "$nginx_test"; then
    pass "nginx config, no warnings"
else
    fail "nginx config: $nginx_test"
fi

modules="$(compose exec -T php php -m)"
missing=""
for ext in $EXTENSIONS; do
    grep -qix "$ext" <<< "$modules" || missing="$missing $ext"
done
count="$(wc -w <<< "$EXTENSIONS" | tr -d ' ')"
if [[ -z "$missing" ]]; then pass "all $count PHP extensions loaded"; else fail "PHP extensions not loaded:$missing"; fi

if [[ $FAILED -ne 0 ]]; then
    echo "Smoke test failed."
    exit 1
fi
echo "Smoke test passed."
