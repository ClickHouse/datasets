#!/usr/bin/env bash
# Prints the SQL a third-party user needs to attach the datasets. None of it needs a configuration
# file: every statement carries its disk inline, anonymous and read-only.
#
#   ./attach.sh database                          ATTACH DATABASE for the whole collection
#   ./attach.sh table <dataset> [<table>] [--database <db>]
#                                                 ATTACH TABLE statements for one dataset (or one table)
#   ./attach.sh reader-config [<dataset>...]      optional config.d file with the disks as *named* disks,
#                                                 for a long-running server that attaches the same
#                                                 datasets repeatedly (one path map instead of one per table)
#
# The data is public and read anonymously from $R2_PUBLIC_URL (data.clickhouse.com).
# Pipe the output into `clickhouse client --multiquery` or `clickhouse local --multiquery`.

source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
load_config

cmd="${1:-}"; shift || true
case "$cmd" in
    database)
        sed -e "s|__DATABASE_DISK__|$(database_public_disk)|" "$REPO_ROOT/infra/reader/attach-database.sql" ;;

    reader-config)
        printf 'storage_configuration:\n  disks:\n'
        printf '    %s:\n' "${DATASETS_DB_DISK:-datasets_db}"
        printf '      type: object_storage\n      object_storage_type: s3\n      metadata_type: plain_rewritable\n'
        printf '      endpoint: %s/%s\n' "$R2_PUBLIC_URL" "${DATASETS_DB_PREFIX:-db/}"
        printf '      no_sign_request: true\n      readonly: true\n      skip_access_check: true\n'
        for ds in "$@"; do
            [ -d "$REPO_ROOT/$ds" ] || die "no such dataset: $ds"
            printf '    %s:\n' "$ds"
            printf '      type: object_storage\n      object_storage_type: s3\n      metadata_type: plain_rewritable\n'
            printf '      endpoint: %s/%s\n' "$R2_PUBLIC_URL" "$(dataset_prefix "$ds")"
            printf '      no_sign_request: true\n      readonly: true\n      skip_access_check: true\n'
        done ;;

    table)
        ds="${1:-}"; shift || true
        [ -n "$ds" ] && [ -d "$REPO_ROOT/$ds" ] || die "usage: attach.sh table <dataset> [<table>] [--database <db>]"
        table=""; database="default"
        while [ $# -gt 0 ]; do
            case "$1" in --database) database="$2"; shift ;; *) table="$1" ;; esac; shift
        done
        files=()
        if [ -n "$table" ]; then files=("$REPO_ROOT/$ds/$table.sql"); [ -f "${files[0]}" ] || die "no table $table in $ds"
        else for f in "$REPO_ROOT/$ds"/*.sql; do files+=("$f"); done; fi
        for f in "${files[@]}"; do
            # CREATE, not ATTACH, for a dictionary: a dictionary has nothing on disk to attach and
            # ClickHouse's parser rejects ATTACH DICTIONARY followed by a definition.
            sed -E -e "s/^ATTACH TABLE datasets\./ATTACH TABLE \`$database\`./" \
                   -e "s/^ATTACH DICTIONARY datasets\./CREATE DICTIONARY IF NOT EXISTS \`$database\`./" \
                   -e "s/'datasets\.([a-z0-9_]+)'/'$database.\1'/g" -e "s/DB 'datasets'/DB '$database'/" \
                   -e "s|disk = 'datasets'|disk = $(dataset_public_disk "$ds")|" "$f"
            echo
        done ;;

    *) sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
