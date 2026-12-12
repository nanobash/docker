FROM php:8.5-fpm

LABEL org.opencontainers.image.authors="Tornike Nanobashvili <tnanobashvili92@gmail.com>"
LABEL org.opencontainers.image.description="PHP-FPM 8.5 with Composer, Symfony CLI, Node.js and the PHP extensions listed in .env"
LABEL org.opencontainers.image.source="https://github.com/nanobash/docker"

# --- Base packages --------------------------------------------------------- #
RUN set -x && \
    apt-get update && \
    apt-get install -y --no-install-recommends git less libatomic1 unzip && \
    rm -rf /var/lib/apt/lists/*

# --- Tooling, copied from official images instead of curl | bash ----------- #
COPY --from=mlocati/php-extension-installer:2 /usr/bin/install-php-extensions /usr/local/bin/
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
COPY --from=ghcr.io/symfony-cli/symfony-cli:v5 /usr/local/bin/symfony /usr/local/bin/symfony
COPY --from=node:26-trixie-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:26-trixie-slim /usr/local/lib/node_modules /usr/local/lib/node_modules

RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx && \
    npm install -g yarn && \
    npm cache clean --force

COPY xdebug.ini /usr/local/etc/php/conf.d/xdebug.ini

# --- PHP extensions, listed in PHP_EXTENSIONS in .env ---------------------- #
# install-php-extensions pulls in each extension's system libraries and
# handles PECL extensions. The supported list is documented in .env.example.
ARG PHP_EXTENSIONS="bcmath exif gd intl pcntl pdo_mysql pdo_pgsql redis zip"

RUN set -e; \
    if [ -n "$PHP_EXTENSIONS" ]; then install-php-extensions $PHP_EXTENSIONS; fi; \
    sed -i 's/^;catch_workers_output = yes/catch_workers_output = yes/' /usr/local/etc/php-fpm.d/www.conf; \
    sed -i 's/^;php_admin_flag\[log_errors\] = on/php_admin_flag[log_errors] = on/' /usr/local/etc/php-fpm.d/www.conf

RUN usermod -u 1000 www-data && \
    groupmod -g 1000 www-data

# CMD and EXPOSE come from the base image: php-fpm in the foreground on port 9000.
