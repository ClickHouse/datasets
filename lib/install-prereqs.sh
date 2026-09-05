#!/usr/bin/env bash
# Installs the common prerequisites on a fresh Ubuntu machine.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config
ensure_prereqs clickhouse aws jq curl wget unzip xz zstd parallel git python3 pip pigz
log "prerequisites installed: clickhouse $(clickhouse --version | head -n1)"
