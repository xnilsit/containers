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
    "org.opencontainers.image.source" = "${SOURCE}"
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
