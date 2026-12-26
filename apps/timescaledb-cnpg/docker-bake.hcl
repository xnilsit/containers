target "docker-metadata-action" {}

variable "APP" {
  default = "timescaledb-cnpg"
}

variable "TS_VERSION" {
  // renovate: datasource=github-releases depName=timescale/timescaledb
  default = "2.32.3"
}

variable "TOOLKIT_VERSION" {
  // renovate: datasource=github-releases depName=timescale/timescaledb-toolkit
  default = "1.30.0"
}

// The PostgreSQL major and Debian codename of the CNPG operand image the
// extension is mounted into. Both are part of the tag home-ops pins.
variable "PG_MAJOR" {
  default = "18"
}

variable "DISTRO" {
  default = "trixie"
}

variable "VERSION" {
  default = "${TS_VERSION}-${PG_MAJOR}-${DISTRO}"
}

variable "SOURCE" {
  default = "https://github.com/timescale/timescaledb"
}

group "default" {
  targets = ["image-local"]
}

target "image" {
  inherits = ["docker-metadata-action"]
  args = {
    TS_VERSION      = "${TS_VERSION}"
    TOOLKIT_VERSION = "${TOOLKIT_VERSION}"
    PG_MAJOR        = "${PG_MAJOR}"
    DISTRO          = "${DISTRO}"
  }
  labels = {
    // The upstream project. image.source is left to the workflow's metadata,
    // which names this repository; GHCR links the package to the repository
    // that label names.
    "org.opencontainers.image.url" = "${SOURCE}"
    "org.opencontainers.image.version" = "${VERSION}"
  }
}

target "image-local" {
  inherits = ["image"]
  output = ["type=docker"]
  tags = ["${APP}:${VERSION}"]
}

// The extension carries compiled .so files that must match the operand
// image's architecture, and the cluster's nodes are amd64 only.
target "image-all" {
  inherits = ["image"]
  platforms = [
    "linux/amd64",
  ]
}
