#!/usr/bin/env bash
# Downloads the workshop OpenTelemetry Collector, if it is not installed yet,
# and prints the path of its executable.
#
# The Collector is the Dynatrace Bindplane Distribution of the OpenTelemetry
# Collector, the build that Dynatrace's OpenInference examples use, because it
# includes the connectors that derive the AI Observability metrics. The version
# is pinned and each download is checked against the published SHA-256.
#
# Progress messages go to stderr, so that only the path goes to stdout.
set -euo pipefail

VERSION="v1.5.1"
REPOSITORY="https://github.com/Dynatrace/dynatrace-bindplane-otel-collector"
BINARY_NAME="dynatrace-bindplane-otel-collector"

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)
    PLATFORM="linux-amd64"
    SHA256="0d346136add8650ed4fa8617623545c9c60bfa5e90e26663352224cfe081300c" ;;
  Linux-aarch64|Linux-arm64)
    PLATFORM="linux-arm64"
    SHA256="112c057f18cc2d94c0f41da4a059109dc9a85d5bc5f62a0f9231f43b0a9ef93e" ;;
  Darwin-arm64)
    PLATFORM="darwin-arm64"
    SHA256="d68c8cc7eb5d55e1a0b034ecaa76e029aa4b8f0a7e137a248552fce92f7c7ba7" ;;
  *)
    echo "ERROR: no Collector build for $(uname -s) $(uname -m)." >&2
    exit 1 ;;
esac

INSTALL_DIR="${HOME}/.workshop/collector/${VERSION}"
BINARY="${INSTALL_DIR}/${BINARY_NAME}"

if [ -x "$BINARY" ]; then
  echo "$BINARY"
  exit 0
fi

ARCHIVE="${BINARY_NAME}-${VERSION}-${PLATFORM}.tar.gz"
DOWNLOAD_DIR="$(mktemp -d)"
trap 'rm -rf "$DOWNLOAD_DIR"' EXIT

echo "Downloading the OpenTelemetry Collector ${VERSION} (about 110 MB)..." >&2
curl -fsSL --retry 3 --retry-delay 2 \
  -o "${DOWNLOAD_DIR}/${ARCHIVE}" \
  "${REPOSITORY}/releases/download/${VERSION}/${ARCHIVE}"

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL="$(sha256sum "${DOWNLOAD_DIR}/${ARCHIVE}" | cut -d ' ' -f 1)"
else
  ACTUAL="$(shasum -a 256 "${DOWNLOAD_DIR}/${ARCHIVE}" | cut -d ' ' -f 1)"
fi
if [ "$ACTUAL" != "$SHA256" ]; then
  echo "ERROR: the downloaded Collector does not match its published checksum." >&2
  echo "Run the command again. If it fails again, tell the instructor." >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
tar -xzf "${DOWNLOAD_DIR}/${ARCHIVE}" -C "$DOWNLOAD_DIR" "$BINARY_NAME"
mv "${DOWNLOAD_DIR}/${BINARY_NAME}" "$BINARY"
chmod +x "$BINARY"
echo "OpenTelemetry Collector installed: ${BINARY}" >&2
echo "$BINARY"
