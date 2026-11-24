#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Run only in the dedicated deployment checkout after making a database backup.
docker compose --env-file .env build
docker compose --env-file .env up -d --wait
docker compose --env-file .env ps
