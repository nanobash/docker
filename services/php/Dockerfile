FROM php:8.5-fpm

LABEL MAINTAINER="Tornike Nanobashvili <tnanobashvili92@gmail.com>"

LABEL DESCRIPTION="Runs PHP version php:8.5-fpm preconfigured by .env variables"

# --- Base packages, SSH server and supervisor ------------------------------ #
RUN set -x && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        git less libatomic1 openssh-server supervisor unzip && \
    rm -rf /var/lib/apt/lists/* && \
    mkdir -p /run/sshd /var/log/supervisor /root/.ssh && \
    chmod 700 /root/.ssh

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
COPY --chmod=600 ssh/id_rsa.pub /root/.ssh/authorized_keys
COPY supervisor/supervisor.conf /etc/supervisor/conf.d/supervisord.conf

# --- PHP extensions, switched on in .env ----------------------------------- #
# install-php-extensions pulls in each extension's system libraries and
# handles PECL extensions, so adding one here is a single line.
ARG PHP_EXT_APCU=false
ARG PHP_EXT_BCMATH=false
ARG PHP_EXT_BZ2=false
ARG PHP_EXT_CALENDAR=false
ARG PHP_EXT_DBA=false
ARG PHP_EXT_EXIF=false
ARG PHP_EXT_GD=false
ARG PHP_EXT_GETTEXT=false
ARG PHP_EXT_GMP=false
ARG PHP_EXT_INTL=false
ARG PHP_EXT_LDAP=false
ARG PHP_EXT_MYSQLI=false
ARG PHP_EXT_PCNTL=false
ARG PHP_EXT_PDO_DBLIB=false
ARG PHP_EXT_PDO_MYSQL=false
ARG PHP_EXT_PDO_ODBC=false
ARG PHP_EXT_PDO_PGSQL=false
ARG PHP_EXT_PGSQL=false
ARG PHP_EXT_REDIS=false
ARG PHP_EXT_SHMOP=false
ARG PHP_EXT_SNMP=false
ARG PHP_EXT_SOAP=false
ARG PHP_EXT_SOCKETS=false
ARG PHP_EXT_SYSVMSG=false
ARG PHP_EXT_SYSVSEM=false
ARG PHP_EXT_SYSVSHM=false
ARG PHP_EXT_TIDY=false
ARG PHP_EXT_XDEBUG=false
ARG PHP_EXT_XSL=false
ARG PHP_EXT_ZIP=false

RUN set -e; exts=""; \
    for pair in \
        apcu:$PHP_EXT_APCU bcmath:$PHP_EXT_BCMATH bz2:$PHP_EXT_BZ2 \
        calendar:$PHP_EXT_CALENDAR dba:$PHP_EXT_DBA exif:$PHP_EXT_EXIF \
        gd:$PHP_EXT_GD gettext:$PHP_EXT_GETTEXT gmp:$PHP_EXT_GMP \
        intl:$PHP_EXT_INTL ldap:$PHP_EXT_LDAP mysqli:$PHP_EXT_MYSQLI \
        pcntl:$PHP_EXT_PCNTL pdo_dblib:$PHP_EXT_PDO_DBLIB \
        pdo_mysql:$PHP_EXT_PDO_MYSQL pdo_odbc:$PHP_EXT_PDO_ODBC \
        pdo_pgsql:$PHP_EXT_PDO_PGSQL pgsql:$PHP_EXT_PGSQL redis:$PHP_EXT_REDIS \
        shmop:$PHP_EXT_SHMOP snmp:$PHP_EXT_SNMP soap:$PHP_EXT_SOAP \
        sockets:$PHP_EXT_SOCKETS sysvmsg:$PHP_EXT_SYSVMSG \
        sysvsem:$PHP_EXT_SYSVSEM sysvshm:$PHP_EXT_SYSVSHM tidy:$PHP_EXT_TIDY \
        xdebug:$PHP_EXT_XDEBUG xsl:$PHP_EXT_XSL zip:$PHP_EXT_ZIP; \
    do \
        if [ "${pair#*:}" = true ]; then exts="$exts ${pair%%:*}"; fi; \
    done; \
    if [ -n "$exts" ]; then install-php-extensions $exts; fi; \
    sed -i 's/^;catch_workers_output = yes/catch_workers_output = yes/' /usr/local/etc/php-fpm.d/www.conf; \
    sed -i 's/^;php_admin_flag\[log_errors\] = on/php_admin_flag[log_errors] = on/' /usr/local/etc/php-fpm.d/www.conf

RUN usermod -u 1000 www-data && \
    groupmod -g 1000 www-data

CMD ["/usr/bin/supervisord"]

EXPOSE 22 9000
