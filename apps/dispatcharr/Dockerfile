# syntax=docker/dockerfile:1

# Upstream's image, rebuilt to run as a non-root user on a read-only root
# filesystem. Upstream's entrypoint has to be root: it rewrites /etc, creates
# its user with groupadd/useradd and drops to it with `su -`. Everything it does
# at runtime that needs root is done here at build time instead, and
# /entrypoint.sh starts the same processes as that user.
#
# Modular mode only: PostgreSQL and Redis are external, and the image runs as
# either the web role (nginx, uwsgi, daphne) or the celery role.
ARG VERSION
FROM ghcr.io/dispatcharr/dispatcharr:${VERSION}

ENV DISPATCHARR_ENV=modular \
    DISPATCHARR_PORT=9191 \
    DJANGO_SETTINGS_MODULE=dispatcharr.settings \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

USER root

RUN \
    set -eux; \
    # The uid upstream drops to by default (PUID=1000).
    if getent passwd 1000 >/dev/null; then \
        userdel --force "$(getent passwd 1000 | cut -d: -f1)"; \
    fi; \
    if getent group 1000 >/dev/null; then \
        groupdel "$(getent group 1000 | cut -d: -f1)"; \
    fi; \
    groupadd --gid 1000 dispatch; \
    useradd --uid 1000 --gid 1000 --home-dir /data --no-create-home --shell /bin/bash dispatch; \
    # The site config is rendered into /tmp at startup (port, IPv6), so keep
    # upstream's as the template. The uwsgi socket moves out of /app, which is
    # read-only here.
    mv /etc/nginx/sites-enabled/default /etc/nginx/dispatcharr.conf.template; \
    sed -i 's#unix:/app/uwsgi.sock#unix:/tmp/uwsgi.sock#g' /etc/nginx/dispatcharr.conf.template; \
    sed -i 's#^socket = /app/uwsgi.sock#socket = /tmp/uwsgi.sock#' /app/docker/uwsgi.modular.ini; \
    grep -q '^socket = /tmp/uwsgi.sock' /app/docker/uwsgi.modular.ini; \
    if grep -q '/app/uwsgi.sock' /etc/nginx/dispatcharr.conf.template; then exit 1; fi; \
    # Upstream collects static files on every start; /app is read-only here.
    cd /app; \
    DJANGO_SECRET_KEY=build-only DISPATCHARR_SKIP_REDIS_CACHE=1 python manage.py collectstatic --noinput; \
    # Django's MEDIA_ROOT (cached EPG and M3U downloads) lives on the volume.
    rm -rf /app/media; \
    ln -s /data/media /app/media; \
    # collectstatic made /data/logs as root; start from an empty volume the
    # runtime user owns.
    rm -rf /data; \
    install -d -o 1000 -g 1000 /data; \
    rm -f /var/log/nginx/*.log

COPY rootfs/ /

USER 1000:1000
WORKDIR /app
VOLUME ["/data"]
EXPOSE 9191

ENTRYPOINT ["/entrypoint.sh"]
CMD ["web"]
