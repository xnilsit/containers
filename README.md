# containers

Container images for [home-ops](https://github.com/xnilsit/home-ops), published to `ghcr.io/xnilsit/<app>`.

| App | Image | What it is |
| --- | --- | --- |
| [dispatcharr](apps/dispatcharr) | `ghcr.io/xnilsit/dispatcharr` | [Dispatcharr](https://github.com/Dispatcharr/Dispatcharr), rebuilt to run as uid 1000 on a read-only root filesystem (modular mode only) |
| [timescaledb-cnpg](apps/timescaledb-cnpg) | `ghcr.io/xnilsit/timescaledb-cnpg` | TimescaleDB (TSL) and the toolkit as a CloudNativePG extension image |

## Layout

Each app is a folder under `apps/` with:

- `Dockerfile`
- `docker-bake.hcl`, which holds the version (`VERSION`, the image tag) and the platforms (`image-all`). Renovate bumps the annotated variables.
- `test.sh` (optional), run against the built image before it is pushed. It gets the image reference as its only argument.

## Builds

[`build.yaml`](.github/workflows/build.yaml) builds every app a change touches:

- **pull requests:** build and test, nothing is pushed
- **pushes to `main`:** build, test, then push `:<VERSION>` and `:rolling`, with a build provenance attestation
- **manual runs:** `mise run remote-build <app> [true]`

Local: `mise run local-build <app>` (needs Docker), `mise run lint`.

## dispatcharr

Upstream's entrypoint has to run as root (it rewrites `/etc`, creates its user and drops to it with `su -`). This image does the root-only parts at build time and replaces the entrypoint with [one](apps/dispatcharr/rootfs/entrypoint.sh) that starts the same processes as uid 1000:

- `web` (the default): migrations, then nginx on 9191 in front of uwsgi and daphne
- `celery`: beat and the workers, once the migrations are in

Both need PostgreSQL (`POSTGRES_*`), Redis (`REDIS_*`) and `DJANGO_SECRET_KEY`, which upstream would generate into `/data/jwt`. Writable paths: `/data` and `/tmp`.

## timescaledb-cnpg

Bundles the library of the TimescaleDB version home-ops runs now, read from `kubernetes/apps/database/timescale/ks.yaml` on home-ops' `main` at build time, so the running cluster keeps working until its update Job runs `ALTER EXTENSION`.
