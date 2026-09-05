#!/usr/bin/env bash
# Prints the SQL (or config) a third-party user needs to attach the datasets.
#
#   ./attach.sh database                          ATTACH DATABASE statement (needs the `datasets` disk in config, see below)
#   ./attach.sh reader-config                     /etc/clickhouse-server/config.d/datasets.yaml defining the read-only `datasets` disk
#   ./attach.sh table <dataset> [<table>] [--database <db>] [--named-disk]
#                                                 ATTACH TABLE statements for one dataset (or one table of it).
#                                                 By default the disk is defined inline (no config changes needed);
#                                                 --named-disk keeps `disk = 'datasets'` from the config.d file.
#
# Credentials are read from config.env / environment (R2_ACCOUNT_ID, R2_BUCKET,
# R2_READONLY_ACCESS_KEY_ID, R2_READONLY_SECRET_ACCESS_KEY); placeholders are printed otherwise.
# Pipe the output into `clickhouse client --multiquery` to execute it.

source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
load_config

acct="${R2_ACCOUNT_ID:-__R2_ACCOUNT_ID__}"
bucket="${R2_BUCKET:-__R2_BUCKET__}"
ro_key="${R2_READONLY_ACCESS_KEY_ID:-__R2_READONLY_ACCESS_KEY_ID__}"
ro_secret="${R2_READONLY_SECRET_ACCESS_KEY:-__R2_READONLY_SECRET_ACCESS_KEY__}"
inline_disk="disk(type = 's3_plain_rewritable', endpoint = 'https://${acct}.r2.cloudflarestorage.com/${bucket}/db/', access_key_id = '${ro_key}', secret_access_key = '${ro_secret}', region = 'auto', readonly = true)"

cmd="${1:-}"; shift || true
case "$cmd" in
    database)
        cat "$REPO_ROOT/database/datasets.sql" ;;
    reader-config)
        sed -e "s|__R2_ACCOUNT_ID__|$acct|g" -e "s|__R2_BUCKET__|$bucket|g" \
            -e "s|__R2_READONLY_ACCESS_KEY_ID__|$ro_key|g" -e "s|__R2_READONLY_SECRET_ACCESS_KEY__|$ro_secret|g" \
            "$REPO_ROOT/infra/reader/config.d/datasets.yaml" ;;
    table)
        ds="${1:-}"; shift || true
        [ -n "$ds" ] && [ -d "$REPO_ROOT/$ds" ] || die "usage: attach.sh table <dataset> [<table>] [--database <db>] [--named-disk]"
        table=""; database="default"; named=0
        while [ $# -gt 0 ]; do
            case "$1" in --database) database="$2"; shift ;; --named-disk) named=1 ;; *) table="$1" ;; esac; shift
        done
        files=()
        if [ -n "$table" ]; then files=("$REPO_ROOT/$ds/$table.sql"); [ -f "${files[0]}" ] || die "no table $table in $ds"
        else for f in "$REPO_ROOT/$ds"/*.sql; do files+=("$f"); done; fi
        for f in "${files[@]}"; do
            sed -E -e "s/^ATTACH (TABLE|DICTIONARY) datasets\./ATTACH \1 \`$database\`./" \
                   -e "s/'datasets\.([a-z0-9_]+)'/'$database.\1'/g" -e "s/DB 'datasets'/DB '$database'/" \
                   -e "$([ "$named" = 1 ] && echo 's/x/x/' || echo "s|disk = 'datasets'|disk = $inline_disk|")" "$f"
            echo
        done ;;
    *) sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
