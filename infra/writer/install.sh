#!/usr/bin/env bash
# Installs and configures the writer ClickHouse server on this (Ubuntu) machine:
#   - clickhouse-server from the official apt repository (systemd service)
#   - one writable plain_rewritable disk per dataset (config.d/datasets.yaml, from lib/writer-disks.sh)
#   - a local `datasets` database holding the writer's own table metadata
# Idempotent: safe to re-run after changing config.env.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
load_config
require_config R2_ACCOUNT_ID R2_BUCKET R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY

if ! dpkg -s clickhouse-server >/dev/null 2>&1; then
    log "installing clickhouse-server from packages.clickhouse.com"
    apt_install apt-transport-https ca-certificates curl gnupg gettext-base
    curl -fsSL 'https://packages.clickhouse.com/rpm/lts/repodata/repomd.xml.key' | $SUDO gpg --dearmor --yes -o /usr/share/keyrings/clickhouse-keyring.gpg
    echo "deb [signed-by=/usr/share/keyrings/clickhouse-keyring.gpg] https://packages.clickhouse.com/deb stable main" | $SUDO tee /etc/apt/sources.list.d/clickhouse.list >/dev/null
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get update -qq >/dev/null
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq clickhouse-server clickhouse-client >/dev/null
fi
command -v envsubst >/dev/null || apt_install gettext-base

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export CLICKHOUSE_PASSWORD
# One writable disk per dataset, generated from the repository: a disk loads the whole path map of its
# prefix when it is created, so a dataset per disk keeps that cost proportional to the dataset.
"$LIB_DIR/writer-disks.sh" > /tmp/datasets-disks.yaml
$SUDO install -m 0600 -o clickhouse -g clickhouse /tmp/datasets-disks.yaml /etc/clickhouse-server/config.d/datasets.yaml
rm -f /tmp/datasets-disks.yaml
$SUDO install -m 0644 "$here/config.d/writer.yaml" /etc/clickhouse-server/config.d/writer.yaml
envsubst '$CLICKHOUSE_PASSWORD' < "$here/users.d/default.yaml.template" | $SUDO tee /etc/clickhouse-server/users.d/default.yaml >/dev/null
$SUDO chmod 0600 /etc/clickhouse-server/config.d/datasets.yaml /etc/clickhouse-server/users.d/default.yaml
$SUDO chown clickhouse:clickhouse /etc/clickhouse-server/config.d/datasets.yaml /etc/clickhouse-server/users.d/default.yaml

$SUDO systemctl enable clickhouse-server >/dev/null 2>&1 || true
$SUDO systemctl restart clickhouse-server
for i in $(seq 1 120); do ch_query "SELECT 1" >/dev/null 2>&1 && break; sleep 2; done
ch_query "SELECT 1" >/dev/null || die "clickhouse-server did not start; see /var/log/clickhouse-server/clickhouse-server.err.log"

# The writer's own metadata stays local. What readers attach is a different rendering of the same
# tables - inline, anonymous, read-only disks instead of named credentialed ones - and a table can hold
# only one of the two, so the published database is written separately by lib/publish.sh.
log "creating the local $DB database"
ch_query "CREATE DATABASE IF NOT EXISTS \`$DB\` ENGINE = Atomic"
DATASET=monitoring create_table "$here/monitoring.sql"
DATASET=monitoring create_table "$here/table_stats.sql"
DATASET=monitoring create_table "$here/dataset_stars.sql"
log "writer ready: $(ch_query "SELECT count() FROM system.tables WHERE database = '$DB'") tables in $DB, $(ch_query "SELECT count() FROM system.disks") disks"
