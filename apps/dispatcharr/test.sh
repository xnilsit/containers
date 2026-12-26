#!/usr/bin/env bash
# Starts both roles the way the cluster does (non-root, read-only root, no
# capabilities) against a throwaway PostgreSQL and Redis, and checks the web
# role answers and the celery role stays up.
set -euo pipefail

image="$1"
net="dispatcharr-test-$$"
secret="$(head -c 32 /dev/urandom | base64 | tr -d '\n')"

cleanup() {
    status=$?
    if [[ ${status} -ne 0 ]]; then
        for c in web celery; do
            echo "::group::${c} logs"
            docker logs "${net}-${c}" 2>&1 | tail -n 200 || true
            echo "::endgroup::"
        done
    fi
    docker rm -f "${net}-web" "${net}-celery" "${net}-pg" "${net}-redis" >/dev/null 2>&1 || true
    docker volume rm -f "${net}-data" >/dev/null 2>&1 || true
    docker network rm "${net}" >/dev/null 2>&1 || true
    exit "${status}"
}
trap cleanup EXIT

docker network create "${net}" >/dev/null
docker volume create "${net}-data" >/dev/null
docker run -d --name "${net}-pg" --network "${net}" \
    -e POSTGRES_DB=dispatcharr -e POSTGRES_USER=dispatch -e POSTGRES_PASSWORD=secret \
    mirror.gcr.io/library/postgres:18 >/dev/null
docker run -d --name "${net}-redis" --network "${net}" mirror.gcr.io/library/redis:8 >/dev/null

run_role() {
    local role="$1"
    shift
    docker run -d --name "${net}-${role}" --network "${net}" \
        --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges \
        -v "${net}-data:/data" \
        -e POSTGRES_HOST="${net}-pg" -e POSTGRES_PASSWORD=secret \
        -e REDIS_HOST="${net}-redis" -e DJANGO_SECRET_KEY="${secret}" \
        -e DISPATCHARR_WEB_HOST="${net}-web" \
        "$@" "${image}" "${role}" >/dev/null
}

run_role web -p 127.0.0.1:9191:9191
run_role celery

echo "waiting for the web role"
for _ in $(seq 1 90); do
    if curl -fsS -o /dev/null http://127.0.0.1:9191/hdhr/discover.json; then
        break
    fi
    sleep 2
done
curl -fsS http://127.0.0.1:9191/hdhr/discover.json
echo
curl -fsS -o /dev/null http://127.0.0.1:9191/
echo "ok: web answers"

# Celery only starts once the migrations are in; give it time to fail.
sleep 30
for c in web celery; do
    if [[ "$(docker inspect --format '{{ .State.Running }}' "${net}-${c}")" != "true" ]]; then
        echo "::error::the ${c} role exited"
        exit 1
    fi
done
grep -q 'entrypoint celery: running' <<<"$(docker logs "${net}-celery" 2>&1)"
echo "ok: both roles are running"
