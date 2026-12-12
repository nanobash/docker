FROM redis:8.12

LABEL org.opencontainers.image.authors="Tornike Nanobashvili <tnanobashvili92@gmail.com>"
LABEL org.opencontainers.image.description="Redis 8 key-value store"
LABEL org.opencontainers.image.source="https://github.com/nanobash/docker"

COPY redis.conf /usr/local/etc/redis/redis.conf

CMD ["redis-server", "/usr/local/etc/redis/redis.conf"]

EXPOSE 6379
