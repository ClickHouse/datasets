#!/usr/bin/env bash
# Prints the SQL (or config) a third-party user needs to attach the datasets.
#
#   ./attach.sh database                          ATTACH DATABASE statement (needs the `datasets` disk in config, see below)
#   ./attach.sh reader-config                     /etc/clickhouse-server/config.d/datasets.yaml defining the anonymous read-only `datasets` disk
#   ./attach.sh table <dataset> [<table>] [--database <db>] [--named-disk]
#                                                 ATTACH TABLE statements for one dataset (or one table of it).
#                                                 By default the disk is defined inline (no config changes needed);
#                                                 --named-disk keeps `disk = 'datasets'` from the config.d file.
#
# The data is public and read anonymously from $R2_PUBLIC_URL (data.clickhouse.com), so the
# printed statements carry no credentials. Pipe the output into `clickhouse client --multiquery`.

source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
load_config

public_url="${R2_PUBLIC_URL:-$DATASETS_PUBLIC_URL_DEFAULT}"
inline_disk="disk(type = 's3_plain_rewritable', endpoint = '${public_url}/db/', no_sign_request = true, readonly = true)"

cmd="${1:-}"; shift || true
case "$cmd" in
    database)
        cat "$REPO_ROOT/infra/reader/attach-database.sql" ;;
    reader-config)
        sed -e "s|$DATASETS_PUBLIC_URL_DEFAULT|$public_url|g" "$REPO_ROOT/infra/reader/config.d/datasets.yaml" ;;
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
