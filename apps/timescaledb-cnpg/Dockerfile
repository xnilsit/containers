# TimescaleDB (TSL edition) + timescaledb_toolkit packaged as a CloudNativePG
# extension image, mounted read-only into the stock CNPG operand via ImageVolume.
#
# Why we build this ourselves: the official ghcr.io/cloudnative-pg/timescaledb-oss
# image is the Debian +dfsg repack with the TSL code stripped (CNCF artifacts may
# not carry TSL). Blocky's `queryLog.type: timescale` calls add_retention_policy(),
# which is TSL-only - on an Apache build the function exists but fails at call
# time. So we need the full packagecloud packages.
#
# The builder stage IS the operand image, so the extension is compiled against
# the exact PostgreSQL major, Debian release and architecture it will run on.
# renovate: datasource=docker depName=ghcr.io/cloudnative-pg/postgresql
ARG BASE=ghcr.io/cloudnative-pg/postgresql:18-minimal-trixie@sha256:0675340b02be838319b9b6f323c206693e519dcd62ec729d539be9f46bb7a2f9

FROM ${BASE} AS builder

# Versions are set in docker-bake.hcl, where Renovate bumps them.
ARG PG_MAJOR
# Debian codename must match the operand image (trixie -> ~debian13 packages)
ARG DISTRO
ARG TS_VERSION
ARG TOOLKIT_VERSION
# The version home-ops runs now. Its .so is bundled so sessions keep working
# until the update Job runs ALTER EXTENSION. Read from home-ops unless set.
ARG TS_PREV_VERSION=
ARG HOME_OPS_TIMESCALE_KS=https://raw.githubusercontent.com/xnilsit/home-ops/main/kubernetes/apps/database/timescale/ks.yaml

USER 0

# Re-fetched on every build, so a deploy in home-ops invalidates the cache here.
ADD ${HOME_OPS_TIMESCALE_KS} /tmp/timescale-ks.yaml

RUN set -eux; \
    : "${PG_MAJOR:?}" "${DISTRO:?}" "${TS_VERSION:?}" "${TOOLKIT_VERSION:?}"; \
    if [ -z "${TS_PREV_VERSION}" ]; then \
      TS_PREV_VERSION="$(sed -nE 's/^[[:space:]]*TIMESCALEDB_IMAGE_TAG: ([0-9.]+)-.*/\1/p' /tmp/timescale-ks.yaml | head -n1)"; \
    fi; \
    test -n "${TS_PREV_VERSION}"; \
    echo "Building ${TS_VERSION} (toolkit ${TOOLKIT_VERSION}), bundling ${TS_PREV_VERSION}, for PG ${PG_MAJOR} on ${DISTRO}"; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl gnupg; \
    curl -fsSL https://packagecloud.io/timescale/timescaledb/gpgkey \
      | gpg --dearmor -o /usr/share/keyrings/timescale.gpg; \
    echo "deb [signed-by=/usr/share/keyrings/timescale.gpg] https://packagecloud.io/timescale/timescaledb/debian/ ${DISTRO} main" \
      > /etc/apt/sources.list.d/timescaledb.list; \
    apt-get update; \
    # The loader package carries timescaledb.control; the version-pinned package
    # carries timescaledb-tsl-<ver>.so. Both are required. Deliberately NOT
    # timescaledb-2-postgresql-N, which bundles every 2.23->2.29 build (341MB).
    apt-get install -y --no-install-recommends \
      "timescaledb-2-loader-postgresql-${PG_MAJOR}" \
      "timescaledb-2-${TS_VERSION}-postgresql-${PG_MAJOR}" \
      "timescaledb-toolkit-postgresql-${PG_MAJOR}"; \
    if [ -n "${TS_PREV_VERSION}" ] && [ "${TS_PREV_VERSION}" != "${TS_VERSION}" ]; then \
      apt-get install -y --no-install-recommends "timescaledb-2-${TS_PREV_VERSION}-postgresql-${PG_MAJOR}"; \
    fi; \
    rm -rf /var/lib/apt/lists/* /tmp/timescale-ks.yaml

# CNPG mounts this image at /extensions/<name> and defaults
# extension_control_path to <mount>/share and dynamic_library_path to <mount>/lib.
# Both extensions share one flat layout - their filenames do not collide - so no
# path overrides are needed on the Cluster.
FROM scratch

ARG PG_MAJOR

COPY --from=builder /usr/lib/postgresql/${PG_MAJOR}/lib/timescaledb*         /lib/
COPY --from=builder /usr/share/postgresql/${PG_MAJOR}/extension/timescaledb* /share/extension/

USER 65532:65532
