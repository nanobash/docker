FROM nginx:1.31

LABEL org.opencontainers.image.authors="Tornike Nanobashvili <tnanobashvili92@gmail.com>"
LABEL org.opencontainers.image.description="Nginx web server with virtual hosts for plain PHP, Laravel and Symfony"
LABEL org.opencontainers.image.source="https://github.com/nanobash/docker"

COPY nginx.conf /etc/nginx/nginx.conf

# One HTTPS server per site. default.conf replaces the image's welcome page.
COPY sites/ /etc/nginx/conf.d/

# ENTRYPOINT and CMD come from the base image, which exposes port 80.
EXPOSE 443
