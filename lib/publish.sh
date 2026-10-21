#!/usr/bin/env bash
# Publishes the reader-facing database into the bucket.
#
# A table definition can name only one disk, and the writer's and the readers' cannot be the same one:
# the writer needs credentials and write access, readers get an anonymous read-only endpoint. So the
# writer keeps its own metadata locally, with named credentialed disks, and what readers attach is a
# separate rendering of the same tables - each ATTACH TABLE carrying an inline public disk - written
# here into the bucket prefix `db/` by a throwaway clickhouse-local that has that prefix writable.
#
# The published metadata is a few dozen small objects and is rebuilt from scratch every time, so it
# always matches this repository exactly. It describes tables; it never touches their data.
#
#   lib/publish.sh [--dry-run] [<dataset>...]      (default: every dataset in the repository)
#
# Run it bare. Naming a dataset does not publish that dataset *as well*, it publishes a database
# containing only that dataset - "rebuilt from scratch every time" above is the whole story, and
# the other 149 tables disappear from what a reader can attach. Done three times in a row on
# 2026-10-11, once per dataset just loaded, and the public database was 3 tables for two hours.
# The tell is the completion line: "published 2 tables" in a collection of 150 is the warning.
# The argument exists for --dry-run comparisons and for a bucket holding one dataset; it is not
# the incremental publish it looks like.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config
r2_require

dry=0; all=0; datasets=()
for a in "$@"; do case "$a" in --dry-run) dry=1 ;; --all) all=1 ;; *) datasets+=("$a") ;; esac; done
if [ ${#datasets[@]} -eq 0 ]; then
    mapfile -t candidates < <(cd "$REPO_ROOT" && for d in */; do d="${d%/}"; ls "$d"/*.sql >/dev/null 2>&1 && echo "$d"; done)
    if [ "$all" = 1 ]; then
        datasets=("${candidates[@]}")
    else
        # Publish what has data. A dataset with none attaches fine and reads as empty, but a reader
        # should not have to guess which of two hundred tables are real; --all publishes the lot.
        for d in "${candidates[@]}"; do
            [ -z "$(r2_ls_keys "$(dataset_prefix "$d")__meta/" | head -n1)" ] || datasets+=("$d")
        done
        log "${#datasets[@]} of ${#candidates[@]} datasets have data in the bucket"
    fi
fi
[ ${#datasets[@]} -gt 0 ] || die "nothing to publish"

db_uuid="$(sed -n -E "s/^UUID '([0-9a-f-]+)'.*/\1/p" "$REPO_ROOT/infra/reader/attach-database.sql")"
[ -n "$db_uuid" ] || die "could not read the database UUID from infra/reader/attach-database.sql"

# The statements a reader would run, in the order the writer creates them (plain tables, then
# dictionaries, then tables whose defaults call dictGet).
render() {
    printf "CREATE DATABASE IF NOT EXISTS \`%s\` UUID '%s' ENGINE = Atomic SETTINGS disk = '%s';\n" \
        "$DB" "$db_uuid" "${DATASETS_DB_DISK:-datasets_db}"
    # The health table is not a dataset directory, but readers should see it.
    sed -E -e "s/^ATTACH TABLE datasets\./ATTACH TABLE \`$DB\`./" \
           -e "s|disk = 'datasets'|disk = $(dataset_public_disk monitoring)|" \
           -e "s|^(SETTINGS disk = .*)(;)\$|\1, max_suspicious_broken_parts = 1000000, max_suspicious_broken_parts_bytes = 10995116277760\2|" \
           "$REPO_ROOT/infra/writer/monitoring.sql"
    echo
    local ds f
    for ds in "${datasets[@]}"; do
        [ -d "$REPO_ROOT/$ds" ] || die "no such dataset: $ds"
        for f in $(grep -L -E '^ATTACH DICTIONARY|dictGet' "$REPO_ROOT/$ds"/*.sql 2>/dev/null) \
                 $(grep -l '^ATTACH DICTIONARY' "$REPO_ROOT/$ds"/*.sql 2>/dev/null) \
                 $(grep -L '^ATTACH DICTIONARY' "$REPO_ROOT/$ds"/*.sql 2>/dev/null | xargs grep -l 'dictGet' 2>/dev/null); do
            [ -e "$f" ] || continue
            # A dictionary is created, not attached - see attach.sh for why.
            # max_suspicious_broken_parts, because a reader cannot clean anything up and the
            # default of 100 stops it attaching the table at all:
            #
            #   Code: 231. Suspiciously many (703 parts, 82.09 GiB in total) broken parts to
            #   remove while maximum allowed broken parts count is 100.
            #
            # The parts are superseded ones the writer has merged away and is still deleting
            # from the bucket - a directory half-removed reads as broken. On a writable disk
            # they would simply be removed; on a read-only one the guard can only ever block
            # the attach, never protect anything, because there is nothing it can do about
            # them. Verified by attaching eubucco this way and counting: 198,263,912 rows,
            # exactly what the writer holds, with 713 parts in that state.
            #
            # Object deletion on R2 runs at a fraction of a part a second, so after a large
            # load the backlog is in the thousands and lasts for days. This is the difference
            # between a collection that can be published after a load and one that cannot.
            #
            # BOTH GUARDS, because they are two settings and raising only the count moves the
            # error rather than clearing it: max_suspicious_broken_parts counts them and
            # max_suspicious_broken_parts_bytes weighs them, defaulting to 1 GiB against the
            # 82 GiB sitting there. The bytes limit takes an explicit ceiling - 10 TiB here -
            # because zero means zero allowed rather than unlimited, which moves the error to
            # "maximum allowed broken parts size is 0.00 B".
            sed -E -e "s/^(ATTACH TABLE )datasets\./\1\`$DB\`./" \
                   -e "s/^ATTACH DICTIONARY datasets\./CREATE DICTIONARY IF NOT EXISTS \`$DB\`./" \
                   -e "s/'datasets\.([a-z0-9_]+)'/'$DB.\1'/g" -e "s/DB 'datasets'/DB '$DB'/" \
                   -e "s|disk = 'datasets'|disk = $(dataset_public_disk "$ds")|" \
                   -e "s|^(SETTINGS disk = .*)(;)\$|\1, max_suspicious_broken_parts = 1000000, max_suspicious_broken_parts_bytes = 10995116277760\2|" "$f"
            echo
        done
    done
}

if [ "$dry" = 1 ]; then render; exit 0; fi

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
"$LIB_DIR/writer-disks.sh" > "$work/config.yaml"    # only datasets_db is used, but it is the same renderer
{ echo "logger: {level: warning, console: false, log: $work/publish.log}"; cat "$work/config.yaml"; } > "$work/c.yaml"

# Everything except __meta/, which is the path map. plain_rewritable names each directory with a random
# string recorded there, so deleting it makes the next publish invent new names for the same
# directories - and every reader that has the database attached is holding the old ones in its disk
# metadata cache. It then reads a key that no longer exists and the whole database fails to attach,
# which a DETACH and ATTACH does not fix (the cache survives both). Keeping the path map keeps the keys
# stable, so republishing is invisible to readers.
log "clearing the published table metadata under ${DATASETS_DB_PREFIX:-db/}"
r2 rm --recursive --quiet --exclude "__meta/*" "s3://$R2_BUCKET/${DATASETS_DB_PREFIX:-db/}" >/dev/null 2>&1 || true

log "publishing ${#datasets[@]} datasets"
render > "$work/publish.sql"
clickhouse local --config-file "$work/c.yaml" --path "$work/ch" --multiquery < "$work/publish.sql" \
    || { tail -20 "$work/publish.log" >&2; die "publishing failed"; }

log "published $(grep -c '^ATTACH ' "$work/publish.sql") tables; verifying as an anonymous reader"
clickhouse local --path "$work/verify" --query "
    ATTACH DATABASE \`$DB\` UUID '$db_uuid' ENGINE = Atomic SETTINGS disk = $(database_public_disk), lazy_load_tables = true;
    SELECT count() FROM system.tables WHERE database = '$DB'" \
    || die "the published database does not attach"
