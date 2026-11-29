#!/usr/bin/env bash
# Phase 2 verification. All project commands execute inside Docker.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "== MVP + Phase 2 Docker test gate =="
docker compose run --rm tests

echo "== Compose configuration (secrets not interpolated) =="
docker compose --profile serve config --no-interpolate >/dev/null

echo "== Git hygiene =="
docker compose run --rm dev git -C /workspace diff --check
docker compose run --rm dev git -C /workspace check-ignore -v \
  private.txt models/ .cache/responses/

echo "== Platform gates =="
echo "Helm and Terraform CLI execution requires the approved containerized tool environment; it is not run by this Docker-only script. Static chart/module checks are covered by the Docker test gate."
