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
            sed -E -e "s/^(ATTACH TABLE )datasets\./\1\`$DB\`./" \
                   -e "s/^ATTACH DICTIONARY datasets\./CREATE DICTIONARY IF NOT EXISTS \`$DB\`./" \
                   -e "s/'datasets\.([a-z0-9_]+)'/'$DB.\1'/g" -e "s/DB 'datasets'/DB '$DB'/" \
                   -e "s|disk = 'datasets'|disk = $(dataset_public_disk "$ds")|" \
                   "$f"
            echo
        done
    done
}

if [ "$dry" = 1 ]; then render; exit 0; fi

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
# --db-only, and it is the whole difference between a two-minute publish and a thirty-minute one.
#
# Only datasets_db is ever referenced here: the CREATE DATABASE names it, and every ATTACH TABLE
# carries its own inline public disk. But ClickHouse instantiates every disk the configuration
# declares, at startup, before it reads a query - and instantiating a plain_rewritable disk means
# enumerating the path map of its whole prefix. With all 153 disks declared that is every object
# of every dataset in the collection, including the ones this run is not publishing and the ones
# a backfill is actively writing: `Listed metadata for 69821 directories` for data/hansard/ while
# Hansard was mid-load, in a run that published oeis, cve and celestrak.
#
# Measured on 2026-11-08, same binary and the same minute: `clickhouse local ... --query "SELECT 1"`
# took 5m43s with the full configuration and 0.897s with this one. The ATTACH statements themselves
# were twelve seconds of a six-minute run.
"$LIB_DIR/writer-disks.sh" --db-only > "$work/config.yaml"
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

# And that every table with rows still has them, which attaching does not tell you. A published
# definition that does not match the data on the disk gives a table that attaches cleanly and
# reads as empty: every part is rejected as unparseable, and the only sign is a row count of
# zero. wspr_spots was published that way - 11,355,243,459 rows on the writer, 0 to a reader -
# because its .sql had been rewritten to the unpartitioned form while the table on the disk was
# still partitioned by toYYYYMM(time), so no part name could be parsed.
#
# One session, not one per table. lazy_load_tables = false loads every table on attach and
# system.parts then holds all the row counts at once; a count() per table would mean several
# hundred process starts, each re-reading the database metadata out of the bucket.
log "verifying the published row counts against the writer"
# Only the tables this run published. The writer carries more than the collection does:
# staging tables a loader is using, the temporary copy an unpartition migration is filling,
# and anything held back from this run's dataset list. All of those legitimately have rows on
# the writer and no published table to compare against, so the set to check is the one named
# in publish.sql, not everything in the database.
sed -nE 's/^ATTACH TABLE `[^`]+`\.`?([a-zA-Z0-9_]+)`?.*/\1/p' "$work/publish.sql" | sort -u > "$work/published.txt"
ch_query "SELECT name FROM system.tables
          WHERE database = '$DB' AND engine LIKE '%MergeTree%' AND coalesce(total_rows, 0) > 0
          ORDER BY name FORMAT TSV" 2>/dev/null | sort > "$work/writer-all.txt"
comm -12 "$work/writer-all.txt" "$work/published.txt" > "$work/writer-nonempty.txt"
clickhouse local --path "$work/verify2" --query "
    ATTACH DATABASE \`$DB\` UUID '$db_uuid' ENGINE = Atomic SETTINGS disk = $(database_public_disk), lazy_load_tables = false;
    SELECT table FROM system.parts WHERE database = '$DB' AND active GROUP BY table HAVING sum(rows) > 0 ORDER BY table FORMAT TSV" \
    2>/dev/null | sort > "$work/reader-nonempty.txt"
empty="$(comm -23 "$work/writer-nonempty.txt" "$work/reader-nonempty.txt")"
if [ -n "$empty" ]; then
    warn "these tables have rows on the writer and none to a reader:"
    printf '  %s\n' $empty >&2
    die "$(wc -w <<<"$empty") published table(s) read as empty; the definition does not match the data"
fi
log "every published table with rows reads back"
