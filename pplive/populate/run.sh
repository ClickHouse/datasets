#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# Long Vu's PPLive crawl (UIUC, January 2007): two tarballs of plain-text files, one per crawl.
#   snapshot/channel<c>_snapshot/<HH>/<HH>_<MM>_channel<c>_<crawler>             one peer id a line
#   partner/channel<c>_partnerlist/<HH>/<HH>_<MM>_channel<c>_<peer>.<crawler>    one probe answer a line:
#     <peer response=N second=S microsecond=U>id id ...</peer count=K>
# The tarballs are size-checked and unpacked into a directory of their own; clickhouse-local reads
# the files, and every file name and line must match the grammar above or the load stops. Each
# table goes through a staging table that must hold exactly the measured number of lines.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl
create_tables

PPLIVE_BASE="${PPLIVE_BASE:-https://dprg.cs.uiuc.edu/traces/data}"
PPLIVE_FILES=("vu-pplive-snapshot.tar.gz 34527969" "vu-pplive-partner.tar.gz 48554068")
PPLIVE_SNAPSHOT_FILES=1994
PPLIVE_PARTNER_FILES=56803
PPLIVE_SNAPSHOT_ROWS=1748140
PPLIVE_PARTNER_ROWS=542691

if [ "${PPLIVE_FORCE:-0}" != 1 ] && [ "$(table_rows pplive_snapshots)" = "$PPLIVE_SNAPSHOT_ROWS" ] \
        && [ "$(table_rows pplive_partners)" = "$PPLIVE_PARTNER_ROWS" ]; then
    log "both tables hold their rows"
    exit 0
fi

mkdir -p "$WORK_DIR/dl"
for spec in "${PPLIVE_FILES[@]}"; do
    read -r f bytes <<<"$spec"
    if [ "$(stat -c %s "$WORK_DIR/dl/$f" 2>/dev/null || echo 0)" != "$bytes" ]; then
        log "downloading $f"
        curl -fsSL --retry 5 -o "$WORK_DIR/dl/$f.part" "$PPLIVE_BASE/$f" || die "downloading $f failed"
        mv "$WORK_DIR/dl/$f.part" "$WORK_DIR/dl/$f"
    fi
    [ "$(stat -c %s "$WORK_DIR/dl/$f")" = "$bytes" ] || die "$f is $(stat -c %s "$WORK_DIR/dl/$f") bytes, expected $bytes"
done
X="$WORK_DIR/x"
rm -rf "$X"; mkdir -p "$X"
for spec in "${PPLIVE_FILES[@]}"; do
    read -r f _ <<<"$spec"
    tar -xzf "$WORK_DIR/dl/$f" -C "$X" --no-same-owner || die "unpacking $f failed"
done
[ "$(find "$X/snapshot" -mindepth 3 -type f | wc -l)" = "$PPLIVE_SNAPSHOT_FILES" ] || die "expected $PPLIVE_SNAPSHOT_FILES snapshot files"
[ "$(find "$X/partner" -mindepth 3 -type f | wc -l)" = "$PPLIVE_PARTNER_FILES" ] || die "expected $PPLIVE_PARTNER_FILES partner files"

# <table> <expected rows> <select>
pplive_load() {
    local table="$1" n="$2" select="$3" staged
    log "loading $table ($n rows)"
    staged="$(create_staging "$table")"
    if ! ch_insert_local "$staged" "$select"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the insert into $table failed"
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table of $table does not hold $n rows"; }
    replace_from_staging "$table" "$staged" move
    log "$table: $(table_rows "$table") rows"
}

# The hour directory must agree with the hour in the file name.
pplive_load pplive_snapshots "$PPLIVE_SNAPSHOT_ROWS" "
    WITH extractGroups(_file, '^([0-9]{2})_([0-9]{2})_channel([12])_(.+)\$') AS g
    SELECT
        toUInt8(g[3]) AS channel, toUInt8(g[1]) AS hour, toUInt8(g[2]) AS minute, g[4] AS crawler,
        line AS peer
    FROM file('$X/snapshot/channel*_snapshot/*/*', LineAsString)
    WHERE throwIf(length(g) != 4 OR g[1] != extract(_path, '/([0-9]{2})/[^/]+\$')
                  OR NOT match(line, '^[0-9a-f]{40}\$'), 'unexpected snapshot file or line') = 0"

pplive_load pplive_partners "$PPLIVE_PARTNER_ROWS" "
    WITH extractGroups(_file, '^([0-9]{2})_([0-9]{2})_channel([12])_([0-9a-f]{40})[.](.+)\$') AS g,
         extractGroups(line, '^<peer response=([0-9]+) second=([0-9]+) microsecond=([0-9]+)>([0-9a-f ]*)</peer count=([0-9]+)>\$') AS l,
         splitByChar(' ', l[4]) AS ids
    SELECT
        toUInt8(g[3]) AS channel, toUInt8(g[1]) AS hour, toUInt8(g[2]) AS minute, g[5] AS crawler,
        g[4] AS peer, toUInt16(l[1]) AS response, toUInt32(l[2]) AS second, toUInt32(l[3]) AS microsecond,
        if(l[4] = '', [], ids) AS partners
    FROM file('$X/partner/channel*_partnerlist/*/*', LineAsString)
    WHERE throwIf(length(g) != 5 OR g[1] != extract(_path, '/([0-9]{2})/[^/]+\$') OR length(l) != 5
                  OR toUInt32(l[5]) != length(if(l[4] = '', [], ids))
                  OR NOT arrayAll(x -> match(x, '^[0-9a-f]{40}\$'), if(l[4] = '', [], ids)),
                  'unexpected partner file or line') = 0"
rm -rf "$X"
log "done; the tarballs stay in $WORK_DIR/dl for a reload"
