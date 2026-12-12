# PHP development environment with Docker

A Docker Compose stack for local PHP development, preconfigured for plain PHP, Laravel and Symfony projects, with HTTPS out of the box.

| Service | Image | Purpose |
|---|---|---|
| `app` | `php:8.5-fpm` | PHP-FPM with Composer, Symfony CLI, Node.js 26 and Yarn |
| `nginx` | `nginx:1.30` | Web server with virtual hosts for PHP, Laravel and Symfony |
| `mysql` | `mysql:9.7` | MySQL (LTS) |
| `postgres` | `postgres:19` | PostgreSQL |
| `redis` | `redis:8.12` | Redis |

PHP extensions are chosen per project with a single line in `.env` and installed with [install-php-extensions](https://github.com/mlocati/docker-php-extension-installer).

## Requirements

- Docker Desktop (or Docker Engine with the Compose plugin)
- [mkcert](https://github.com/FiloSottile/mkcert) for trusted local HTTPS: `brew install mkcert`

## Getting started

1. **Create your configuration**

   ```bash
   cp .env.example .env
   ```

   Set `WEB_ROOT` to the folder holding your projects, and adjust `PHP_EXTENSIONS` if your project needs more than the defaults (see [PHP extensions](#php-extensions)).

2. **Generate the local certificate and SSH key**

   ```bash
   ./bin/setup.sh
   ```

   This creates a TLS certificate for `homeland.local` and `*.homeland.local`, signed by mkcert's local CA, plus an SSH key for the `app` container. Both are git-ignored and stay on your machine.

3. **Add the hostnames**

   ```bash
   echo "127.0.0.1 homeland.local laravel.homeland.local symfony.homeland.local" | sudo tee -a /etc/hosts
   ```

4. **Start the stack**

   ```bash
   docker compose up -d --build
   ```

## Project layout

Each virtual host serves a folder inside `WEB_ROOT`:

| Host | Document root in `WEB_ROOT` |
|---|---|
| `homeland.local` | `html/` |
| `laravel.homeland.local` | `laravel/public/` |
| `symfony.homeland.local` | `symfony/public/` |

## PHP extensions

`PHP_EXTENSIONS` in `.env` lists the extensions installed in the `app` image:

```dotenv
PHP_EXTENSIONS="bcmath exif gd intl pcntl pdo_mysql pdo_pgsql redis zip"
```

| Group | Extensions |
|---|---|
| Enabled by default | `bcmath` `exif` `gd` `intl` `pcntl` `pdo_mysql` `pdo_pgsql` `redis` `zip` |
| Common, optional | `apcu` `mysqli` `sockets` `xdebug` |
| Other supported | `bz2` `calendar` `dba` `gettext` `gmp` `ldap` `pdo_dblib` `pdo_odbc` `pgsql` `shmop` `snmp` `soap` `sysvmsg` `sysvsem` `sysvshm` `tidy` `xsl` |

Extensions built into PHP, such as `ctype`, `curl`, `dom`, `mbstring`, `opcache` and `pdo_sqlite`, are always available and need no entry. After changing the list, rebuild the image:

```bash
docker compose up -d --build app
```

## HTTPS

Each host has an HTTP config and an HTTPS config in `services/nginx/sites/`. To serve a host over HTTPS (with HTTP redirecting to it), select the `ssl.` variant in `.env` and rebuild nginx:

```dotenv
DOCKER_NGINX_DEFAULT=ssl.default.conf
DOCKER_NGINX_LARAVEL=ssl.laravel.conf
DOCKER_NGINX_SYMFONY=ssl.symfony.conf
```

```bash
docker compose up -d --build nginx
```

## Everyday commands

```bash
docker compose exec app bash        # shell in the PHP container
docker compose exec app composer install
docker compose logs -f nginx        # follow a service's logs
docker compose down                 # stop (data volumes are kept)
docker compose build --pull         # rebuild with the latest patch releases
```

SSH is also available for IDE remote interpreters, from your machine only:

```bash
ssh -i services/php/ssh/id_rsa -p 2222 root@127.0.0.1
```

## Connecting to the databases

| Service | From the `app` container | From your machine | Default credentials |
|---|---|---|---|
| MySQL | `mysql:3306` | `127.0.0.1:3306` | `root` / `root` |
| PostgreSQL | `postgres:5432` | `127.0.0.1:5432` | `postgres` / `postgres` |
| Redis | `redis:6379` | `127.0.0.1:6379` | no password |

Database ports are published on `127.0.0.1` only. MySQL and PostgreSQL data live in named volumes and survive `docker compose down`; `docker compose down -v` deletes them.

## Xdebug

Add `xdebug` to `PHP_EXTENSIONS` in `.env` and rebuild the `app` service. Xdebug connects to your IDE at `host.docker.internal:9003` with the IDE key `PHPSTORM`; see `services/php/xdebug.ini`.

## Git inside the container

Commits made inside `app` use `GIT_USER_NAME` and `GIT_USER_EMAIL` from `.env`, so no personal identity is baked into the image.
