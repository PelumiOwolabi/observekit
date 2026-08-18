#!/bin/bash
# Runs on the Flask EC2 instance via SSM (AWS-RunShellScript), not locally.
# A non-zero exit here fails the whole SSM command, which is what the
# GitHub Actions workflow treats as a failed deployment.
set -euo pipefail

APP_DIR="/opt/observekit"
SERVICE_NAME="observekit"
METRICS_PORT="8000"

cd "$APP_DIR"
git fetch origin main
git reset --hard origin/main

"$APP_DIR/venv/bin/pip" install -q -r app/requirements.txt

systemctl restart "$SERVICE_NAME"

echo "Waiting 30s for the service to come up..."
sleep 30

if curl -sf "http://127.0.0.1:${METRICS_PORT}/metrics" > /dev/null; then
  echo "Health check passed: /metrics is responding on port ${METRICS_PORT}."
else
  echo "Health check FAILED: /metrics did not respond on port ${METRICS_PORT}." >&2
  systemctl status "$SERVICE_NAME" --no-pager || true
  exit 1
fi
