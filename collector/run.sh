#!/usr/bin/env bash
# Starts the workshop OpenTelemetry Collector in this terminal.
#
# The Collector listens on localhost:4318 and sends to Dynatrace with
# DT_ENDPOINT and DT_API_TOKEN from .env. Leave the terminal open while you use
# the application. Press Ctrl+C to stop the Collector.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$REPO_DIR/.env"

if [ ! -f "$ENV_FILE" ]; then
  echo "ERROR: .env was not found at $ENV_FILE"
  echo "Complete Lab 0 first."
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

for VARIABLE in DT_ENDPOINT DT_API_TOKEN; do
  VALUE="${!VARIABLE:-}"
  if [ -z "$VALUE" ] || [ "$VALUE" = "PASTE_HERE" ]; then
    echo "ERROR: $VARIABLE is not set in .env"
    echo "Complete Lab 0, Step 2, then run this command again."
    exit 1
  fi
done

if [[ "$DT_ENDPOINT" != */api/v2/otlp ]]; then
  echo "ERROR: DT_ENDPOINT in .env must end with /api/v2/otlp"
  exit 1
fi

COLLECTOR="$(bash "$SCRIPT_DIR/install.sh")"

# The Collector reads a remote-management file from its working directory if
# one exists. Run it from its own directory, where there is none.
WORK_DIR="${HOME}/.workshop/collector/run"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

echo ""
echo "=============================================================="
echo " OpenTelemetry Collector"
echo "=============================================================="
echo " Receives from: http://localhost:4318 (this Codespace only)"
echo " Sends to:      $DT_ENDPOINT"
echo ""
echo " Leave this terminal open. Press Ctrl+C to stop the Collector."
echo "=============================================================="
echo ""

# The Collector logs one JSON object per line; format_logs.py prints each as a
# short "time LEVEL message" line.
"$COLLECTOR" \
  --config "$SCRIPT_DIR/config.yaml" \
  --logging "$SCRIPT_DIR/logging.yaml" 2>&1 \
  | python3 -u "$SCRIPT_DIR/format_logs.py"
