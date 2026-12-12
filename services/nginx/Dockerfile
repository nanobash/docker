FROM nginx:1.30

LABEL org.opencontainers.image.authors="Tornike Nanobashvili <tnanobashvili92@gmail.com>"
LABEL org.opencontainers.image.description="Nginx web server with virtual hosts for plain PHP, Laravel and Symfony"
LABEL org.opencontainers.image.source="https://github.com/nanobash/docker"

COPY nginx.conf /etc/nginx/nginx.conf

ARG NGINX_DEFAULT=default.conf
ARG NGINX_SYMFONY=symfony.conf
ARG NGINX_LARAVEL=laravel.conf

COPY sites/${NGINX_DEFAULT} /etc/nginx/conf.d/${NGINX_DEFAULT}
COPY sites/${NGINX_LARAVEL} /etc/nginx/conf.d/${NGINX_LARAVEL}
COPY sites/${NGINX_SYMFONY} /etc/nginx/conf.d/${NGINX_SYMFONY}

# ENTRYPOINT and CMD come from the base image, which exposes port 80.
EXPOSE 443
