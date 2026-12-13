#!/usr/bin/env bash
#
# Builds and starts the whole stack in a separate Compose project, checks that
# it works end to end, then removes it again. Used by CI; runs locally too.
#
# Usage:  ./bin/smoke-test.sh                    default PHP_EXTENSIONS from .env.example
#         ./bin/smoke-test.sh --all-extensions   every extension listed in .env.example
#
# Requires ./bin/setup.sh to have run (TLS certificate). The test stack runs
# PostgreSQL, MariaDB and MySQL together and uses its own host ports (18080, 18443, 13306,
# 13307, 15432, 16379, 18025, 11025), so it does not clash with your own stack
# or anything else on the standard ports.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_EXAMPLE="$ROOT/.env.example"
PROJECT="nanobash-smoke"
HOST="homeland.local"
HTTP_PORT=18080
HTTPS_PORT=18443
MAILPIT_UI_PORT=18025
# A non-default ID, so the USER_ID build argument is exercised
TEST_USER_ID=1234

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
mkdir -p "$WORK/webroot/html" "$WORK/webroot/laravel/public" "$WORK/webroot/symfony/public"
for app in laravel symfony; do
    echo "<?php echo '$app front controller ', \$_SERVER['REQUEST_URI'];" > "$WORK/webroot/$app/public/index.php"
done

cat > "$WORK/webroot/html/index.php" <<'PHP'
<?php
header('Content-Type: text/plain');
$check = function (string $name, callable $probe) {
    try { $result = $probe(); echo "ok   $name $result\n"; }
    catch (Throwable $e) { echo "FAIL $name ", $e->getMessage(), "\n"; }
};
$check('php', fn () => PHP_VERSION);
$check('mariadb', fn () => (new PDO('mysql:host=mariadb', 'root', 'root'))->query('select version()')->fetchColumn());
$check('mysql', fn () => (new PDO('mysql:host=mysql', 'root', 'root'))->query('select version()')->fetchColumn());
$check('postgres', fn () => (new PDO('pgsql:host=postgres', 'postgres', 'postgres'))->query('show server_version')->fetchColumn());
$check('redis', function () { $r = new Redis(); $r->connect('redis'); return $r->info()['redis_version']; });
$check('mail()', fn () => mail('smoke@example.com', 'Smoke test', 'Hello from the smoke test') ? 'accepted' : throw new RuntimeException('mail() returned false'));
PHP

cat > "$WORK/.env" <<EOF
COMPOSE_PROFILES=postgres,mariadb,mysql
WEB_ROOT=$WORK/webroot
DOCKER_NGINX_HTTP_PORT=$HTTP_PORT
DOCKER_NGINX_HTTPS_PORT=$HTTPS_PORT
DOCKER_MARIADB_PORT=13306
DOCKER_MYSQL_PORT=13307
DOCKER_POSTGRES_PORT=15432
DOCKER_REDIS_PORT=16379
DOCKER_MAILPIT_UI_PORT=$MAILPIT_UI_PORT
DOCKER_MAILPIT_SMTP_PORT=11025
USER_ID=$TEST_USER_ID
GROUP_ID=$TEST_USER_ID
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
    # --rmi local removes the images this project built (php, nginx); the
    # downloaded mysql, mariadb, postgres, redis and mailpit images and the
    # build cache stay.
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

for app in laravel symfony; do
    app_host="$app.$HOST"
    app_body="$(curl -s --cacert "$CA" --resolve "$app_host:$HTTPS_PORT:127.0.0.1" "https://$app_host:$HTTPS_PORT/some/route")"
    if [[ "$app_body" == "$app front controller /some/route" ]]; then
        pass "$app_host routes through its front controller"
    else
        fail "$app_host /some/route: $app_body"
    fi
done

subject="$(curl -s "http://127.0.0.1:$MAILPIT_UI_PORT/api/v1/messages" | grep -o '"Subject":"[^"]*"' | head -1)"
if [[ "$subject" == '"Subject":"Smoke test"' ]]; then pass "Mailpit received the mail"; else fail "Mailpit inbox: ${subject:-empty}"; fi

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

php_ini="$(compose exec -T php php -r 'echo php_ini_loaded_file(), " ", error_reporting() === E_ALL ? "E_ALL" : error_reporting();')"
if [[ "$php_ini" == "/usr/local/etc/php/php.ini E_ALL" ]]; then pass "development php.ini"; else fail "php.ini: $php_ini"; fi

user_id="$(compose exec -T php id -u www-data)"
if [[ "$user_id" == "$TEST_USER_ID" ]]; then pass "www-data has USER_ID $TEST_USER_ID"; else fail "www-data UID: $user_id"; fi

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
