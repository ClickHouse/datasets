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

dry=0; all=0; incremental=0; datasets=()
for a in "$@"; do case "$a" in
    --dry-run) dry=1 ;; --all) all=1 ;; --incremental) incremental=1 ;;
    *) datasets+=("$a") ;;
esac; done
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

# Every table definition must say `disk = 'datasets'`. That string is a placeholder, not a disk:
# the writer rewrites it to the dataset's own credentialed disk and this script rewrites it to the
# inline anonymous one a reader uses. A definition that names its real disk works on the writer and
# then publishes a statement nobody else can run - the throwaway clickhouse-local below has no such
# disk and the whole publish dies with `Code: 479 ... Unknown disk`, 53 minutes in, after db/ has
# already been cleared. wikipedia/*.sql shipped that way on 2026-11-09. Checked here because this is
# where it costs the most to find out late.
bad="$(grep -l "SETTINGS disk = '" "$REPO_ROOT"/*/*.sql 2>/dev/null \
       | xargs grep -L "SETTINGS disk = 'datasets'" 2>/dev/null || true)"
[ -z "$bad" ] || die "these name a real disk instead of the 'datasets' placeholder:
$bad"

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
    # And so is the record of when each table last changed, on the same disk.
    sed -E -e "s/^ATTACH TABLE datasets\./ATTACH TABLE \`$DB\`./" \
           -e "s|disk = 'datasets'|disk = $(dataset_public_disk monitoring)|" \
           "$REPO_ROOT/infra/writer/table_stats.sql"
    echo
    # And the website's star counts, copied out of a private Cloud service by lib/record-stars.sh.
    sed -E -e "s/^ATTACH TABLE datasets\./ATTACH TABLE \`$DB\`./" \
           -e "s|disk = 'datasets'|disk = $(dataset_public_disk monitoring)|" \
           "$REPO_ROOT/infra/writer/dataset_stars.sql"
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

# publish_incrementally - write only the definitions that are new or changed, retire the ones
# that are gone, and leave the rest of the bucket untouched.
#
# A full publish clears db/ and rewrites all 577 definitions, which is 28 minutes of latency to
# move a few hundred kilobytes. Almost every publish changes none of them.
#
# Why it is built the way it is, which is not the obvious way:
#
#   * The published file is not the rendered statement. ClickHouse stores its own canonical
#     rendering - `ATTACH TABLE _ UUID '...'`, identifiers backticked, comments stripped,
#     index_granularity appended - so comparing against the rendered text would call every
#     table changed. The canonical form is produced by executing the same statements into a
#     throwaway Atomic database on a LOCAL disk, which costs no object storage at all and then
#     matches the published bytes exactly (verified over 11 tables, byte for byte).
#
#   * A writable attach of the published database is impossible. The published tables' data
#     lives on other disks entirely, and a writable Atomic database insists on a UUID-to-path
#     mapping for each one on its own disk:
#         Code: 49. Cannot find UUID mapping for ..., it's a bug (LOGICAL_ERROR)
#     With readonly = true the same attach succeeds, which is how every reader works. So the
#     changes are applied with clickhouse-disks, which goes through the metadata layer without
#     attaching anything.
#
#   * clickhouse-disks has no remove, so this path cannot retire a table at all. It does not
#     try: a diff with any removals falls back to the full rebuild, which is the proven tool
#     and is the right one for a rare event. Moving the file aside instead was tried and is
#     worse - the moved object stays under the publish prefix, where the next run's listing
#     picks it up as a published table that the local side does not have, and every
#     subsequent incremental publish then believes the whole collection has been removed.
#
#   * `write --path-from` silently writes nothing. It has to come in on stdin.
#
#   * The snapshot has to be invalidated by hand. __meta/snapshot.bin is what readers read
#     instead of listing, and nothing in clickhouse-disks updates it, so a reader would go on
#     seeing the old table list. Deleting it makes readers fall back to listing - which is
#     correct but slower for them - so a server is then started with the disk configured and
#     left for 75 s, which is `metadata_snapshot_write_delay_ms` plus margin, and it writes a
#     fresh one from a full listing. Verified: 12 of 12 tables through the regenerated file.
publish_incrementally() {
    local local_db canon published changed gone n_new n_changed n_gone

    log "rendering the canonical form of ${#datasets[@]} datasets locally"
    { printf "CREATE DATABASE \`%s\` UUID '%s' ENGINE = Atomic;\n" "$DB" "$db_uuid"
      tail -n +2 "$work/publish.sql"; } > "$work/canon.sql"
    canon="$(python3 "$LIB_DIR/publish-canon.py" "$work/canon.sql" "$work/canon")" \
        || die "the definitions do not load even locally; not touching the bucket"
    [ -d "$canon" ] || die "no canonical definitions were produced"

    log "reading what is published"
    # One request for the lot rather than one a file. Trailing newline normalised: the stored
    # object has one and the local file does not.
    clickhouse local --query "
        SELECT splitByChar('/', _path)[-1] AS name,
               cityHash64(trim(TRAILING '\n' FROM arrayStringConcat(groupArray(line), '\n'))) AS h
        FROM s3('$(r2_public_url "${DATASETS_DB_PREFIX:-db/}")*/*.sql', NOSIGN, LineAsString)
        GROUP BY name ORDER BY name FORMAT TSV" > "$work/published.tsv" 2>/dev/null || : > "$work/published.tsv"

    # One query over the whole directory, the same shape as the published side, so the two
    # hashes are computed by identical code and a difference means a real difference.
    clickhouse local --query "
        SELECT splitByChar('/', _path)[-1] AS name,
               cityHash64(trim(TRAILING '\n' FROM arrayStringConcat(groupArray(line), '\n'))) AS h
        FROM file('$canon/*.sql', LineAsString)
        GROUP BY name ORDER BY name FORMAT TSV" > "$work/local.tsv" \
        || die "could not hash the canonical definitions"
    [ -s "$work/local.tsv" ] || die "no canonical definitions to compare; not touching the bucket"
    sort -o "$work/local.tsv" "$work/local.tsv"
    sort -o "$work/published.tsv" "$work/published.tsv"

    # New or changed: in local, with no identical line in published. Gone: published names
    # that local does not have at all.
    comm -23 "$work/local.tsv" "$work/published.tsv" | cut -f1 > "$work/write.txt"
    comm -13 <(cut -f1 "$work/local.tsv") <(cut -f1 "$work/published.tsv") > "$work/gone.txt"
    n_new=$(comm -13 <(cut -f1 "$work/published.tsv") <(cut -f1 "$work/local.tsv") | grep -c . || true)
    n_changed=$(( $(grep -c . "$work/write.txt" || true) - n_new ))
    n_gone=$(grep -c . "$work/gone.txt" || true)
    log "$n_new new, $n_changed changed, $n_gone removed, $(( $(grep -c . "$work/local.tsv") - n_new - n_changed )) unchanged"

    if [ "$n_gone" -gt 0 ]; then
        log "$n_gone table(s) are gone and this path cannot remove them; rebuilding in full"
        return 1
    fi
    if [ "$n_new" = 0 ] && [ "$n_changed" = 0 ]; then
        log "nothing to publish"
        return 0
    fi

    local disks="clickhouse disks --config-file $work/disks.yaml --disk ${DATASETS_DB_DISK:-datasets_db} --query"
    { cat "$work/c.yaml"
      printf 'path: %s/dsk/\nworkload_path: %s/dsk/workload/\nuser_files_path: %s/dsk/files/\ntmp_path: %s/dsk/tmp/\n' \
          "$work" "$work" "$work" "$work"; } > "$work/disks.yaml"
    mkdir -p "$work/dsk/workload" "$work/dsk/files" "$work/dsk/tmp" "$work/dsk/retired"

    # In parallel: about a second an object one at a time (1,126 took 17 minutes on 2026-12-13).
    # Writing a file into an existing directory leaves the path map alone, so concurrent writers
    # do not race; creating the directory does change it, so the first file goes alone - after
    # that the database directory exists for everyone.
    local first
    first="$(grep -m1 . "$work/write.txt")"
    $disks "write /$db_dir/$first" < "$canon/$first" || die "could not write $first"
    grep . "$work/write.txt" | tail -n +2 | DISKS="$disks" DIR="$db_dir" CANON="$canon" \
        xargs -r -P "${PUBLISH_JOBS:-16}" -I{} bash -c '$DISKS "write /$DIR/$1" < "$CANON/$1"' _ {} \
        || die "could not write every definition"

    log "invalidating the reader snapshot and rebuilding it"
    r2 rm --quiet "s3://$R2_BUCKET/${DATASETS_DB_PREFIX:-db/}__meta/snapshot.bin" >/dev/null 2>&1 || true
    snapshot_rebuild
}

# snapshot_rebuild - bring __meta/snapshot.bin back after a clickhouse-disks change.
#
# Nothing in clickhouse-disks writes it. A server with the disk configured lists the prefix on
# startup and the debounced writer emits a fresh file a minute later, so the cheapest way to
# get a correct one is to start a server, wait out the delay, and stop it.
snapshot_rebuild() {
    local port="${PUBLISH_SNAPSHOT_PORT:-19818}" pid
    { printf 'logger: {level: warning, console: false, log: %s/snap.log, errorlog: %s/snap.err}\n' "$work" "$work"
      printf 'path: %s/snap/\ntmp_path: %s/snap/tmp/\nuser_files_path: %s/snap/files/\n' "$work" "$work" "$work"
      printf 'listen_host: 127.0.0.1\ntcp_port: %s\nmark_cache_size: 268435456\n' "$port"
      printf "users: {default: {password: '', profile: default, networks: {ip: '127.0.0.1'}}}\n"
      printf 'profiles: {default: {}}\nquotas: {default: {}}\n'
      cat "$work/config.yaml"; } > "$work/snap.yaml"
    clickhouse server --config-file "$work/snap.yaml" >"$work/snap.out" 2>&1 &
    pid=$!
    local i
    for i in $(seq 1 60); do
        env -u CLICKHOUSE_PASSWORD -u CLICKHOUSE_USER clickhouse client --port "$port" -q "SELECT 1" >/dev/null 2>&1 && break
        sleep 1
    done
    sleep "${PUBLISH_SNAPSHOT_WAIT:-75}"
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    [ -n "$(r2_ls_keys "${DATASETS_DB_PREFIX:-db/}__meta/snapshot.bin")" ] \
        || warn "the snapshot was not rebuilt; readers will list the prefix instead, which is slower but correct"
}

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

render > "$work/publish.sql"
db_dir="store/${db_uuid:0:3}/$db_uuid"

if [ "$incremental" = 1 ] && publish_incrementally; then
    :
else
    # Everything except __meta/, which is the path map. plain_rewritable names each directory with a random
    # string recorded there, so deleting it makes the next publish invent new names for the same
    # directories - and every reader that has the database attached is holding the old ones in its disk
    # metadata cache. It then reads a key that no longer exists and the whole database fails to attach,
    # which a DETACH and ATTACH does not fix (the cache survives both). Keeping the path map keeps the keys
    # stable, so republishing is invisible to readers.
    log "clearing the published table metadata under ${DATASETS_DB_PREFIX:-db/}"
    r2 rm --recursive --quiet --exclude "__meta/*" "s3://$R2_BUCKET/${DATASETS_DB_PREFIX:-db/}" >/dev/null 2>&1 || true

    log "publishing ${#datasets[@]} datasets"
    clickhouse local --config-file "$work/c.yaml" --path "$work/ch" --multiquery < "$work/publish.sql" \
        || { tail -20 "$work/publish.log" >&2; die "publishing failed"; }
fi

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
