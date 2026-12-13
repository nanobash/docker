# PHP development environment with Docker

[![CI](https://github.com/nanobash/docker/actions/workflows/ci.yaml/badge.svg)](https://github.com/nanobash/docker/actions/workflows/ci.yaml)

A Docker Compose stack for local PHP development, preconfigured for plain PHP, Laravel and Symfony projects, with HTTPS out of the box.

| Service | Container | Image | Purpose |
|---|---|---|---|
| `php` | `nanobash-php-1` | `php:8.5-fpm` | PHP-FPM with Composer, Symfony CLI, Node.js 26 and Yarn |
| `nginx` | `nanobash-nginx-1` | `nginx:1.30` | Web server with virtual hosts for PHP, Laravel and Symfony |
| `postgres` | `nanobash-postgres-1` | `postgres:19` | PostgreSQL, started by default (see [Choosing the databases](#choosing-the-databases)) |
| `mariadb` | `nanobash-mariadb-1` | `mariadb:12.3` | MariaDB (LTS), optional |
| `mysql` | `nanobash-mysql-1` | `mysql:9.7` | MySQL (LTS), optional |
| `redis` | `nanobash-redis-1` | `redis:8.12` | Redis |
| `mailpit` | `nanobash-mailpit-1` | `axllent/mailpit:v1.35` | Catches mail sent by your apps, with a web inbox |

The Compose project is named `nanobash`, so containers, images, volumes and the network are prefixed with it: for example `nanobash-php-1`, `nanobash_postgres` and `nanobash_default`. `docker compose` commands and connections between services use the short service names (`php`, `postgres`, `mariadb`, `mysql`, `redis`, `mailpit`).

PHP extensions are chosen per project with a single line in `.env` and installed with [install-php-extensions](https://github.com/mlocati/docker-php-extension-installer).

## Requirements

- Docker Desktop (or Docker Engine with the Compose plugin)
- [mkcert](https://github.com/FiloSottile/mkcert) for trusted local HTTPS: `brew install mkcert`

## Getting started

1. **Create your configuration**

   ```bash
   cp .env.example .env
   ```

   Set `WEB_ROOT` to the folder holding your projects, choose the databases with `COMPOSE_PROFILES` (see [Choosing the databases](#choosing-the-databases)), and adjust `PHP_EXTENSIONS` if your project needs more than the defaults (see [PHP extensions](#php-extensions)). On Linux, also set `USER_ID` and `GROUP_ID` to the output of `id -u` and `id -g` (see [File ownership](#file-ownership)).

2. **Create the projects folder**

   The default `WEB_ROOT` is `../webroot`, next to this repository. Create it with a first page for `homeland.local`:

   ```bash
   mkdir -p ../webroot/html && echo '<?php phpinfo();' > ../webroot/html/index.php
   ```

   See [Project layout](#project-layout) for where Laravel and Symfony projects go.

3. **Generate the local certificate**

   ```bash
   ./bin/setup.sh
   ```

   This creates a TLS certificate for `homeland.local` and `*.homeland.local`, signed by mkcert's local CA. It is git-ignored and stays on your machine. nginx needs it to start.

4. **Add the hostnames**

   ```bash
   echo "127.0.0.1 homeland.local laravel.homeland.local symfony.homeland.local" | sudo tee -a /etc/hosts
   ```

5. **Start the stack**

   ```bash
   docker compose up -d --build
   ```

   Open https://homeland.local.

## Project layout

Each virtual host serves a folder inside `WEB_ROOT`:

| Host | Document root in `WEB_ROOT` |
|---|---|
| `homeland.local` | `html/` |
| `laravel.homeland.local` | `laravel/public/` |
| `symfony.homeland.local` | `symfony/public/` |

## PHP extensions

`PHP_EXTENSIONS` in `.env` lists the extensions installed in the `nanobash-php` image:

```dotenv
PHP_EXTENSIONS="bcmath exif gd intl pcntl pdo_mysql pdo_pgsql redis zip"
```

| Group | Extensions |
|---|---|
| Enabled by default | `bcmath` `exif` `gd` `intl` `pcntl` `pdo_mysql` `pdo_pgsql` `redis` `zip` |
| Common, optional | `apcu` `mysqli` `sockets` `xdebug` |
| Other supported | `bz2` `calendar` `dba` `gettext` `gmp` `ldap` `pdo_dblib` `pdo_odbc` `pgsql` `shmop` `snmp` `soap` `sysvmsg` `sysvsem` `sysvshm` `tidy` `xsl` |

After changing the list, rebuild the image:

```bash
docker compose up -d --build php
```

PHP runs with its bundled development `php.ini` (`php.ini-development`), which reports and logs all errors.

## HTTPS

Every site is served over HTTPS with HTTP/2, using the certificate from `./bin/setup.sh`. Plain HTTP requests are redirected to HTTPS. Each site has one config in `services/nginx/sites/`; the certificate and the redirect are set once in `services/nginx/nginx.conf`.

`./bin/setup.sh` also adds mkcert's local CA to your system and browser trust stores, so browsers trust the certificate without warnings. To create a new certificate, for example after it expires, run `./bin/setup.sh --force` and restart nginx:

```bash
docker compose restart nginx
```

The site configs and `nginx.conf` are copied into the nginx image, so after editing them, rebuild nginx:

```bash
docker compose up -d --build nginx
```

## Everyday commands

```bash
docker compose exec php bash        # shell in the PHP container
docker compose exec php composer install
docker compose logs -f nginx        # follow requests and errors for all sites
docker compose down                 # stop (data volumes are kept)
docker compose build --pull         # rebuild with the latest patch releases
```

## Using the PHP container from your IDE

IDEs can run PHP, Composer and tests inside the `php` service directly, with no SSH. In PhpStorm:

1. Open **Settings → PHP**, click **…** next to **CLI Interpreter**, then **+ → From Docker, Vagrant, VM, WSL, Remote…**
2. Choose **Docker Compose**, select this repository's `docker-compose.yaml` and the `php` service.
3. Under **Lifecycle**, choose **Connect to existing container**, so the IDE uses your running stack.
4. Set the path mapping from your projects folder (`WEB_ROOT`) to `/var/www`.

PHPUnit, Composer and run configurations then execute in `nanobash-php-1`, and with Xdebug installed you can debug them as well.

## Connecting to the databases

| Service | From the `nanobash-php-1` container | From your machine | Default credentials |
|---|---|---|---|
| PostgreSQL | `postgres:5432` | `127.0.0.1:5432` | `postgres` / `postgres` |
| MariaDB | `mariadb:3306` | `127.0.0.1:3306` | `root` / `root` |
| MySQL | `mysql:3306` | `127.0.0.1:3307` | `root` / `root` |
| Redis | `redis:6379` | `127.0.0.1:6379` | no password |
| Mailpit (SMTP) | `mailpit:1025` | `127.0.0.1:1025` | none |

Database ports are published on `127.0.0.1` only. PostgreSQL, MariaDB and MySQL data live in the named volumes `nanobash_postgres`, `nanobash_mariadb` and `nanobash_mysql` and survive `docker compose down`; `docker compose down -v` deletes them.

## Choosing the databases

PostgreSQL, MariaDB and MySQL are [Compose profiles](https://docs.docker.com/compose/how-tos/profiles/): each starts only when its profile is enabled, so by default only one database runs. Redis and Mailpit always start. Each database has its own port on your machine (see [Connecting to the databases](#connecting-to-the-databases)), so any combination can run at the same time.

**Choose the default** with `COMPOSE_PROFILES` in `.env`, as a comma-separated list. `docker compose up -d` then starts:

| `COMPOSE_PROFILES` | Starts |
|---|---|
| `postgres` (default) | PostgreSQL |
| `mariadb` | MariaDB |
| `mysql` | MySQL |
| `postgres,mariadb` | PostgreSQL and MariaDB |
| `postgres,mariadb,mysql` | all three |

**Choose for a single run** with `--profile`, which replaces the `.env` value for that command. Repeat it to start more than one:

```bash
docker compose --profile mariadb up -d                     # MariaDB only
docker compose --profile postgres --profile mysql up -d    # PostgreSQL and MySQL
```

**Add one to a running stack** by naming its service:

```bash
docker compose up -d mariadb
```

`php` waits for the databases that are running. The PHP extensions `pdo_pgsql` and `pdo_mysql` are installed by default; `pdo_mysql` works with both MariaDB and MySQL. `docker compose down` stops them all.

Each server keeps its data in its own volume, which stays when its profile is off. MariaDB cannot read a MySQL 9 data directory, so moving a project from one to the other means a dump and import, not a volume swap.

If your `.env` was created before PostgreSQL became a profile, add `postgres` to `COMPOSE_PROFILES` (for example `COMPOSE_PROFILES=postgres,mariadb`), or PostgreSQL will not start. An `.env` with no `COMPOSE_PROFILES` at all starts no database. An `.env` from before MySQL moved to port 3307 also sets `DOCKER_MYSQL_PORT=3306`, which clashes with MariaDB when both run: change it to `3307`.

## Smoke test

`bin/smoke-test.sh` builds and starts the stack in a separate Compose project (`nanobash-smoke`), checks it end to end and removes it again, including the images it built. It checks:

- HTTPS with the mkcert certificate, the redirect from HTTP and HTTP/2
- PHP connecting to PostgreSQL, MariaDB, MySQL and Redis
- the Laravel and Symfony hosts routing requests through their front controller
- PHP's `mail()` arriving in Mailpit
- the nginx configuration, with no warnings
- the development `php.ini` and the configured `www-data` user ID
- every PHP extension in the list being loaded

```bash
./bin/smoke-test.sh                    # default PHP_EXTENSIONS
./bin/smoke-test.sh --all-extensions   # every supported extension
```

It needs `./bin/setup.sh` to have run. The test stack uses its own host ports (18080, 18443, 13306, 13307, 15432, 16379, 18025 and 11025), so your own stack can keep running.

[GitHub Actions](.github/workflows/ci.yaml) validates the Compose file, runs ShellCheck and runs the smoke test with both extension sets on every commit to every branch, on pull requests from forks and weekly. [Dependabot](.github/dependabot.yaml) checks weekly for new versions of the actions and images and opens a pull request for each, which CI then tests.

## Mail with Mailpit

Mailpit accepts every email the apps send and shows it in a web inbox at http://localhost:8025, instead of delivering it. Nothing reaches real recipients.

- PHP's `mail()` goes to Mailpit with no setup (see `services/php/mailpit.ini`).
- Laravel: set `MAIL_MAILER=smtp`, `MAIL_HOST=mailpit` and `MAIL_PORT=1025` in the project's `.env`.
- Symfony: set `MAILER_DSN=smtp://mailpit:1025` in the project's `.env`.

The inbox and SMTP ports are set with `DOCKER_MAILPIT_UI_PORT` and `DOCKER_MAILPIT_SMTP_PORT` in `.env`.

## Xdebug

Add `xdebug` to `PHP_EXTENSIONS` in `.env` and rebuild the `php` service. Xdebug connects to your IDE at `host.docker.internal:9003` with the IDE key `PHPSTORM`; see `services/php/xdebug.ini`. To debug web requests in PhpStorm, add a server under **Settings → PHP → Servers** named after the host (for example `homeland.local`) and map your projects folder to `/var/www`.

## File ownership

PHP-FPM handles web requests as the `www-data` user. Its user and group ID come from `USER_ID` and `GROUP_ID` in `.env` (default 1000), so files your app writes, such as caches, logs and uploads, belong to you on the host. On Linux, set them to the output of `id -u` and `id -g`, then rebuild:

```bash
docker compose up -d --build php
```

`docker compose exec php` runs commands as root. To create files as your own user instead, for example with Composer or npm, run them as `www-data`:

```bash
docker compose exec --user www-data php composer install
```

Docker Desktop on macOS and Windows maps file ownership itself, so the defaults work there.

## Git inside the container

Commits made inside `nanobash-php-1` use `GIT_USER_NAME` and `GIT_USER_EMAIL` from `.env`, so no personal identity is baked into the image.

## License

[MIT](LICENSE)
