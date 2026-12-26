target "docker-metadata-action" {}

variable "APP" {
  default = "dispatcharr"
}

variable "VERSION" {
  // renovate: datasource=docker depName=ghcr.io/dispatcharr/dispatcharr
  default = "0.35.1"
}

variable "SOURCE" {
  default = "https://github.com/Dispatcharr/Dispatcharr"
}

group "default" {
  targets = ["image-local"]
}

target "image" {
  inherits = ["docker-metadata-action"]
  args = {
    VERSION = "${VERSION}"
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

target "image-all" {
  inherits = ["image"]
  platforms = [
    "linux/amd64",
  ]
}
