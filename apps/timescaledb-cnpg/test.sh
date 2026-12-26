#!/usr/bin/env bash
# Checks the built image carries the libraries home-ops depends on. It is a
# scratch image with no shell, so this lists its filesystem instead of running it.
#
#   - the TSL library: an Apache-only build deploys fine and only fails when
#     blocky calls add_retention_policy() at startup
#   - the library of the version home-ops runs now: without it the running
#     cluster breaks on rollout, before the update Job runs ALTER EXTENSION
set -euo pipefail

image="$1"
ks_url="https://raw.githubusercontent.com/xnilsit/home-ops/main/kubernetes/apps/database/timescale/ks.yaml"

version="$(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.version" }}' "${image}")"
ts_version="${version%%-*}"
prev="$(curl -fsSL "${ks_url}" | sed -nE 's/^[[:space:]]*TIMESCALEDB_IMAGE_TAG: ([0-9.]+)-.*/\1/p' | head -n1)"
[[ -n "${ts_version}" && -n "${prev}" ]]

cid="$(docker create "${image}" /none)"
trap 'docker rm -f "${cid}" >/dev/null' EXIT
entries="$(docker export "${cid}" | tar -t)"

fail=0
for want in "lib/timescaledb-tsl-${ts_version}.so" "lib/timescaledb-${ts_version}.so" "lib/timescaledb-${prev}.so" "share/extension/timescaledb.control" "share/extension/timescaledb_toolkit.control"; do
    if grep -qx "${want}" <<<"${entries}"; then
        echo "ok: ${want}"
    else
        echo "::error::${want} is missing from ${image}"
        fail=1
    fi
done
exit "${fail}"
