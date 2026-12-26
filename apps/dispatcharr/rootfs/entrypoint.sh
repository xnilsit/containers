#!/usr/bin/env bash
# Starts the processes upstream's docker/entrypoint.sh (web) and
# docker/entrypoint.celery.sh (celery) start in modular mode, without root.
#
#   web     migrations, then nginx on $DISPATCHARR_PORT in front of uwsgi
#           (which starts daphne for the websockets)
#   celery  the beat scheduler and the dvr and default workers, once the
#           web role has applied the migrations
#
# Both roles need POSTGRES_* and REDIS_* (as upstream) and DJANGO_SECRET_KEY,
# which upstream generates into /data/jwt and here comes from the environment.
set -euo pipefail

role="${1:-web}"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') entrypoint ${role}: $*"
}

if [[ -z "${DJANGO_SECRET_KEY:-}" ]]; then
    log "DJANGO_SECRET_KEY is not set"
    exit 1
fi

export POSTGRES_DB="${POSTGRES_DB:-dispatcharr}"
export POSTGRES_USER="${POSTGRES_USER:-dispatch}"
export POSTGRES_HOST="${POSTGRES_HOST:-localhost}"
export POSTGRES_PORT="${POSTGRES_PORT:-5432}"
export REDIS_HOST="${REDIS_HOST:-localhost}"
export REDIS_PORT="${REDIS_PORT:-6379}"
export DISPATCHARR_TIME_ZONE="${DISPATCHARR_TIME_ZONE:-${TZ:-UTC}}"
export DISPATCHARR_LOG_LEVEL="${DISPATCHARR_LOG_LEVEL:-INFO}"
export DISPATCHARR_LOG_LEVEL="${DISPATCHARR_LOG_LEVEL^^}"
export UWSGI_WORKERS="${UWSGI_WORKERS:-4}"
export CELERY_MAX_WORKERS="${CELERY_MAX_WORKERS:-6}"
export CELERY_MIN_WORKERS="${CELERY_MIN_WORKERS:-1}"

# The libpq variables psql and pg_isready read, from upstream's POSTGRES_SSL_*.
if [[ "${POSTGRES_SSL:-false}" == "true" ]]; then
    export PGSSLMODE="${POSTGRES_SSL_MODE:-verify-full}"
    [[ -n "${POSTGRES_SSL_CA_CERT:-}" ]] && export PGSSLROOTCERT="${POSTGRES_SSL_CA_CERT}"
    [[ -n "${POSTGRES_SSL_CERT:-}" ]] && export PGSSLCERT="${POSTGRES_SSL_CERT}"
    [[ -n "${POSTGRES_SSL_KEY:-}" ]] && export PGSSLKEY="${POSTGRES_SSL_KEY}"
fi

# What upstream's 03-init-dispatcharr.sh creates. /data/media backs /app/media.
mkdir -p \
    /data/backups /data/logos /data/cache/logos /data/cache/sd_posters \
    /data/recordings /data/uploads/m3us /data/uploads/epgs /data/m3us /data/epgs \
    /data/plugins /data/models /data/scripts /data/logs \
    /data/media/cached_epg /data/media/cached_m3u

pids=()

# Stops every child on SIGTERM, and when any one of them exits on its own, so
# the container restarts instead of running with a process missing.
shutdown() {
    trap - TERM INT
    log "stopping"
    for pid in "${pids[@]}"; do
        kill -TERM "${pid}" 2>/dev/null || true
    done
    wait || true
}
trap 'shutdown; exit 0' TERM INT

supervise() {
    local status=0
    wait -n "${pids[@]}" || status=$?
    log "a process exited (status ${status})"
    shutdown
    # Every process here is meant to run for good, so even a clean exit fails.
    exit $((status == 0 ? 1 : status))
}

wait_for_postgres() {
    log "waiting for PostgreSQL at ${POSTGRES_HOST}:${POSTGRES_PORT}"
    until PGPASSWORD="${POSTGRES_PASSWORD:-}" pg_isready -q -h "${POSTGRES_HOST}" -p "${POSTGRES_PORT}" -U "${POSTGRES_USER}" -d "${POSTGRES_DB}"; do
        sleep 1
    done
}

case "${role}" in
    web)
        wait_for_postgres
        # Waits for Redis and, in modular mode, clears everything but Celery's keys.
        python /app/scripts/wait_for_redis.py
        python manage.py migrate --noinput

        mkdir -p /tmp/nginx
        sed "s/NGINX_PORT/${DISPATCHARR_PORT}/g" /etc/nginx/dispatcharr.conf.template > /tmp/nginx/dispatcharr.conf
        if ! grep -qs . /proc/net/if_inet6; then
            log "IPv6 is not available, nginx listens on IPv4 only"
            sed -i '/listen \[::\]:/d' /tmp/nginx/dispatcharr.conf
        fi
        nginx -t -q
        nginx &
        pids+=("$!")

        uwsgi --ini /app/docker/uwsgi.modular.ini --disable-logging &
        pids+=("$!")

        log "running"
        supervise
        ;;
    celery)
        wait_for_postgres
        log "waiting for the web role to apply migrations"
        until python manage.py migrate --check >/dev/null 2>&1; do
            sleep 2
        done

        celery --quiet -A dispatcharr beat -l info --schedule /tmp/celerybeat-schedule &
        pids+=("$!")
        # The dvr queue runs the long, I/O-bound recordings on threads.
        celery --quiet -A dispatcharr worker -Q dvr -n dvr@%h --pool=threads --concurrency=20 -l info &
        pids+=("$!")
        celery --quiet -A dispatcharr worker -Q celery,plugins -n default@%h \
            --autoscale="${CELERY_MAX_WORKERS},${CELERY_MIN_WORKERS}" -l info &
        pids+=("$!")

        log "running"
        supervise
        ;;
    *)
        exec "$@"
        ;;
esac
