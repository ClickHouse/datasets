# The text Usenet backup on the Internet Archive.
# https://archive.org/details/textusenet-backup_r  (and 29 sibling items)
#
# A news spool dumped in 2022: 1,914 hierarchy tarballs across 30 items, 0.98 TB compressed.
# One file per article in a diablo/INN directory tree.
#
# Download, verify the size, then parse - streaming was tried first and is wrong for this
# source. Reading the tarball straight off archive.org through tarfile works until the
# connection drops, and on this collection it drops often: repeated
# UNEXPECTED_EOF_WHILE_READING from both urllib and curl on the same file. The danger is that
# the failure is SILENT - a truncated gzip stream ends tarfile cleanly rather than raising - so
# a half-read hierarchy would look finished and every group in it would be recorded complete.
#
# A unit is a hierarchy, and it is all or nothing. The newsgroup cannot be the unit: the spool
# interleaves a parent group with its children, so no group can be declared finished before the
# tar ends (see convert.py). So rows go to a per-hierarchy staging table as they are parsed and
# are moved into textusenet_articles in one step at the end, with the ledger written from the
# same pass. The main table therefore never holds a hierarchy the ledger does not describe,
# which is what the monitor checks.
#
# Resuming is by tar member, not by group. gzip cannot be seeked, so a restart reads the stream
# again from the beginning - but the checkpoint in $STATE_DIR/ckpt/<hier> records how many
# members were consumed by the last acknowledged batch, and the converter drops everything below
# that mark without parsing it. The staged rows, the per-group tallies and the mark all advance
# together, so a 408 GB hierarchy survives an interruption without re-inserting anything.
#
# What is missing. The 30 items are named for the first letter of the hierarchy and the ones for
# a, c, e, g, h, n and u were never uploaded, so alt.*, comp.*, news.* and uk.* are absent
# entirely. See textusenet_articles.sql.

TEXTUSENET_ITEM_BASE="${TEXTUSENET_ITEM_BASE:-https://archive.org/download}"
# Connections per tarball, and the size above which they are worth the extra metadata request.
# The Archive is donation-funded and only ever has one of our tarballs in flight per worker,
# so this does not go up.
TEXTUSENET_CONNS="${TEXTUSENET_CONNS:-8}"
TEXTUSENET_ARIA_MIN="${TEXTUSENET_ARIA_MIN:-52428800}"      # 50 MiB
TEXTUSENET_UA="${TEXTUSENET_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# One hierarchy at a time by default: the parse is CPU-bound and the source is the Internet
# Archive, which is a donation-funded service and not a CDN to hammer.
TEXTUSENET_JOBS="${TEXTUSENET_JOBS:-2}"
# TSV per batch. Two batches can exist at once, so this is half the intermediate disk a load
# needs on top of the tarball, whatever the size of the hierarchy.
TEXTUSENET_BATCH_MB="${TEXTUSENET_BATCH_MB:-2048}"

# textusenet_index <dest> - "<item> <hierarchy> <bytes>" for every tarball in the collection.
textusenet_index() {
    local dest="$1"
    [ -s "$dest" ] && { echo "$dest"; return 0; }
    python3 - "$dest" <<'PY'
import json, sys, urllib.request, concurrent.futures
UA = {"User-Agent": "ClickHouse public datasets (datasets@clickhouse.com)"}
items = list("0123456789bdfijklmopqrstvwxyz")
def fetch(i):
    url = "https://archive.org/metadata/textusenet-backup_%s" % i
    try:
        d = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120))
    except Exception:
        return []
    out = []
    for f in d.get("files", []):
        name = f["name"]
        if not name.endswith(".tar.gz"):
            continue
        hier = name[:-7]
        # The items carry a couple of packaging artefacts alongside the hierarchies -
        # `pack.sh.tar.gz` (201 bytes) and `sizes.txt.tar.gz` (410 bytes). A Usenet hierarchy
        # is a single name component, so anything with a dot in it is not one.
        if "." in hier or not hier:
            continue
        out.append(("textusenet-backup_%s" % i, hier, int(f.get("size", 0))))
    return out
rows = []
with concurrent.futures.ThreadPoolExecutor(8) as ex:
    for r in ex.map(fetch, items):
        rows.extend(r)
if len(rows) < 1000:
    sys.exit("only %d hierarchies found in the index; the collection has about 1,900" % len(rows))
rows.sort(key=lambda r: r[2])           # smallest first, so a run produces data early
with open(sys.argv[1], "w") as out:
    for item, hier, size in rows:
        out.write("%s\t%s\t%d\n" % (item, hier, size))
PY
    [ -s "$dest" ] || die "could not build the hierarchy index"
    echo "$dest"
}

# textusenet_expected_size <item> <hierarchy> - the byte count archive.org states for the file.
textusenet_expected_size() {
    curl -sS --fail --max-time 120 "https://archive.org/metadata/$1" 2>/dev/null \
    | python3 -c '
import json, sys
want = sys.argv[1] + ".tar.gz"
d = json.load(sys.stdin)
for f in d.get("files", []):
    if f["name"] == want:
        print(int(f.get("size", 0))); break
else:
    print(0)
' "$2"
}

# textusenet_table_exists <table>
textusenet_table_exists() {
    [ "$(ch_query "SELECT count() FROM system.tables WHERE database = '$DB' AND name = '$1'" 2>/dev/null)" = 1 ]
}

# textusenet_stage_name <hierarchy> - deterministic, so a resume finds the table it left behind.
textusenet_stage_name() {
    printf 'textusenet_stage_%s' "$(printf '%s' "$1" | tr -c 'a-zA-Z0-9_' '_')"
}

# textusenet_node <item> - prints "<d1> <d2> <dir>", the two storage nodes that hold an item
# and its path on them, cached per item.
#
# The URL is built rather than followed. `archive.org/download/<item>/<file>` is a 302 to
# whichever node the Archive picks, and from this host it picks European ones that frequently
# will not accept a connection at all: measured 3 of 4 small tarballs timing out after 30
# seconds, having already been handed the redirect, while both of the item's own nodes answered
# in under a second. A tarball that fails on the first node is retried on the second.
textusenet_node() {
    local item="$1" cache line
    cache="$STATE_DIR/nodes/$item"
    if [ ! -s "$cache" ]; then
        mkdir -p "$(dirname "$cache")"
        line="$(curl -sS --fail --retry 5 --retry-delay 5 --retry-all-errors --max-time 120 \
                     -A "$TEXTUSENET_UA" "https://archive.org/metadata/$item" 2>/dev/null \
                | python3 -c '
import json, sys
m = json.load(sys.stdin)
s = m.get("workable_servers") or [x for x in (m.get("d1"), m.get("d2")) if x]
if not s:
    sys.exit(1)
print(s[0], s[1] if len(s) > 1 else s[0], m.get("dir", "/items/" + m.get("metadata", {}).get("identifier", "")))
')" || return 1
        [ -n "$line" ] || return 1
        printf '%s\n' "$line" > "$cache"
    fi
    cat "$cache"
}

# textusenet_download <item> <hierarchy> <dest> <expected bytes>
#
# aria2c for the big ones, wget for the small. One connection to a node gives about 3 MB/s and
# eight give 100 MB/s, which on rec.tar.gz at 408 GB is the difference between an hour and a
# fortnight; below the threshold the extra metadata request costs more than it saves.
#
# NOT fetch(), AND NOT `wget -O`. The shared fetch() ends in `wget --continue ... -O "$dest"`,
# and --continue does nothing when -O is given: wget reopens the output and starts again at byte
# zero. Verified against this collection - a 1 MB partial file grew to 6.9 GB in three minutes,
# which is a fresh download, not a resume. The result is correct, so it is invisible on a 40 MB
# tarball; on rec.tar.gz, at 408 GB, it is the difference between resuming and never finishing.
#
# `wget -P <dir>` writes <dir>/<basename of url>, which is the name we want anyway, and resumes
# properly: truncating a complete file to 12 MB and re-running restores it to a byte-identical
# copy. Each attempt must make progress or there is no point in another.
textusenet_download() {
    local item="$1" hier="$2" dest="$3" expected="$4"
    local d1 d2 dir host url attempt got before
    read -r d1 d2 dir <<<"$(textusenet_node "$item")"
    if [ -z "${d1:-}" ]; then
        warn "$hier: could not read $item's node list; falling back to the redirect"
        d1=""; d2=""
    fi
    for host in "$d1" "$d2" ""; do
        if [ -n "$host" ]; then
            url="https://$host$dir/$hier.tar.gz"
        else
            [ -n "${d1:-}" ] && continue        # only fall back when the metadata was unreadable
            url="$TEXTUSENET_ITEM_BASE/$item/$hier.tar.gz"
        fi
        for attempt in 1 2 3 4 5 6; do
            got="$(stat -c%s "$dest" 2>/dev/null || echo 0)"
            [ "$got" = "$expected" ] && return 0
            [ "$attempt" = 1 ] || log "$hier: resuming at $(numfmt --to=iec "$got")/$(numfmt --to=iec "$expected") (attempt $attempt)"
            before="$got"
            if [ "$expected" -ge "$TEXTUSENET_ARIA_MIN" ] && command -v aria2c >/dev/null; then
                aria2c -x "$TEXTUSENET_CONNS" -s "$TEXTUSENET_CONNS" -k 50M --continue=true \
                       --max-tries=10 --retry-wait=10 --timeout=60 --connect-timeout=30 \
                       --lowest-speed-limit=100K --console-log-level=error \
                       --file-allocation=none --summary-interval=0 --allow-overwrite=false \
                       -U "$TEXTUSENET_UA" -d "$(dirname "$dest")" -o "$(basename "$dest")" "$url" \
                       >/dev/null 2>&1 || true
            else
                wget -q --continue --tries=10 --waitretry=10 --timeout=60 --connect-timeout=30 \
                     -U "$TEXTUSENET_UA" -P "$(dirname "$dest")" "$url" || true
            fi
            got="$(stat -c%s "$dest" 2>/dev/null || echo 0)"
            [ "$got" = "$expected" ] && return 0
            if [ "$got" = "$before" ] && [ "$attempt" -gt 1 ]; then
                warn "$hier: no progress on $host at $(numfmt --to=iec "$got") of $(numfmt --to=iec "$expected")"
                break                            # try the other node
            fi
        done
    done
    [ "$(stat -c%s "$dest" 2>/dev/null || echo 0)" = "$expected" ]
}

# textusenet_append_staging <table> <staging>  - returns non-zero if anything failed.
#
# Compact first, and the reason is a part count, not a byte count. Merges are stopped on the
# staging table for the whole load so that a failed batch can be undone by part name, which
# means parts only ever accumulate: each 4 GB batch flushes roughly sixteen of them, because
# min_insert_block_size_bytes cuts a block every 256 MB. rec reached 2,791 parts, and
# MOVE PARTITION refuses more than max_parts_to_move at once:
#
#   Code: 252. Cannot move 2791 parts at once, the limit is 1000.
#
# The limit can simply be raised, and that was the first instinct - a move is metadata, so why
# rewrite 426 GB to avoid it? Because on plain_rewritable a rename is a copy plus a delete, each
# part carries about thirty objects, and R2 sustains a few object operations a second: 2,791
# parts is eight to twelve hours of serial renames. Letting the merges run first collapses it to
# a few dozen parts, and merges read and write in parallel. So: start them, wait for the count
# to come down, stop them again, then move.
#
# Everything below is checked. An earlier version ignored the result of the move, so when rec's
# failed the loader went on to write the ledger and delete the tarball and the checkpoint, and
# logged success - leaving the ledger claiming 54,353,053 articles that were not in the table.
textusenet_append_staging() {
    local t="$1" s="$2" p parts waited=0
    ch_query "SYSTEM START MERGES \`$DB\`.\`$s\`" >/dev/null 2>&1 || true
    while :; do
        parts="$(ch_query "SELECT count() FROM system.parts
                           WHERE database = '$DB' AND table = '$s' AND active")"
        [ "${parts:-0}" -le 400 ] && break
        [ "$waited" -ge 21600 ] && { warn "$s: still $parts parts after six hours of merging"; break; }
        [ $((waited % 600)) = 0 ] && log "$s: compacting before the move, $parts parts left"
        sleep 60; waited=$((waited + 60))
    done
    # Still, then move: a merge starting underneath the move makes it wait and time out.
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$s\`" >/dev/null 2>&1 || true
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts
                         WHERE database = '$DB' AND table = '$s' AND active ORDER BY 1"); do
        ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`
                  SETTINGS max_parts_to_move = 100000" \
            || { warn "$s: moving partition $p into $t failed"; return 1; }
    done
    # The staging table is larger than max_table_size_to_drop (50 GB by default) once a
    # hierarchy of any size has been through it, and the server refuses the DROP without this.
    ch_query "DROP TABLE \`$DB\`.\`$s\` SETTINGS max_table_size_to_drop = 0" \
        || { warn "$s: could not be dropped after the move"; return 1; }
}

# textusenet_write_ledger <hierarchy> <ckpt dir> <db counts tsv>
#
# One ledger row per group, with `articles` from the parser's tallies and `rows_loaded` from the
# database itself. Keeping the two columns independently sourced is the whole point of the
# table: filling both from the same counter would make the monitor's "every group loaded what
# the parser found" check agree with itself forever.
textusenet_write_ledger() {
    local hier="$1" ck="$2" dbcounts="$3"
    local tally="$ck/tally.tsv" rows="$ck/ledger.tsv"
    awk -F'\t' '{a[$1]+=$2; u[$1]+=$3; b[$1]+=$4}
                END {for (g in a) printf "%s\t%d\t%d\t%d\n", g, a[g], u[g], b[g]}' "$ck/counts" \
        | sort > "$tally"
    # join on the group name; a group on one side only is a disagreement, not a row to write.
    local only
    only="$(join -t$'\t' -v1 -v2 -o 0 "$tally" "$dbcounts" | head -5)"
    if [ -n "$only" ]; then
        warn "$hier: these groups are in the parser's tallies or the table but not both: $(tr '\n' ' ' <<<"$only")"
        return 1
    fi
    join -t$'\t' -j1 -o 1.1,1.2,2.2,1.3,1.4 "$tally" "$dbcounts" \
        | awk -F'\t' -v h="$hier" -v ts="$(date -u +'%Y-%m-%d %H:%M:%S')" 'BEGIN {OFS="\t"}
              {print h, $1, $2, $3, $4, $5, ts}' > "$rows"
    [ -s "$rows" ] || { warn "$hier: no ledger rows to write"; return 1; }
    ch_insert_file textusenet_groups "$rows" TSV
}

# textusenet_group_counts <staging> <dest tsv> - what the database holds, per spool group.
#
# The spool group is the directory the article was filed in, which is the front of `path`:
# `dk/edb/.art1` is dk.edb. It is NOT the `newsgroup` column - that one comes from the article's
# own Newsgroups header and names whatever the poster typed, including groups in hierarchies
# this dataset does not contain. Only the path says where the spool actually put it.
textusenet_group_counts() {
    local s="$1" dest="$2"
    ch_query "SELECT replaceAll(substring(path, 1, length(path) - position(reverse(path), '/')), '/', '.') AS g,
                     count()
              FROM \`$DB\`.\`$s\` GROUP BY g ORDER BY g FORMAT TSV" > "$dest"
}

# textusenet_finish <hierarchy> <staging> <ckpt dir> <tarball>
#
# The swap, and the one place where a crash could duplicate data. The marker is written BEFORE
# the move: if this dies half way the next run sees it, finishes whatever is left and writes the
# ledger, rather than concluding the hierarchy was never loaded and staging all 408 GB again.
textusenet_finish() {
    local hier="$1" stage="$2" ck="$3" tgz="$4"
    : > "$ck/swapped"
    if textusenet_table_exists "$stage"; then
        textusenet_append_staging textusenet_articles "$stage" || {
            warn "$hier: the swap failed; the staged rows are still in $stage and the checkpoint is kept"
            return 1
        }
    fi
    textusenet_write_ledger "$hier" "$ck" "$ck/dbcounts.tsv" || return 1
    rm -f "$tgz"
    rm -rf "$ck"
}

# textusenet_load_hierarchy <item> <hierarchy>
textusenet_load_hierarchy() {
    local item="$1" hier="$2"
    local url="$TEXTUSENET_ITEM_BASE/$item/$hier.tar.gz"
    local tgz="$WORK_DIR/$hier.tar.gz"
    local work="$WORK_DIR/h-$hier"
    local ck="$STATE_DIR/ckpt/$hier"
    local stage; stage="$(textusenet_stage_name "$hier")"

    # An interrupted swap: the rows are committed, only the finishing is owed.
    if [ -f "$ck/swapped" ]; then
        log "$hier: finishing an interrupted swap"
        textusenet_finish "$hier" "$stage" "$ck" "$tgz" || return 1
        log "$hier: swap completed"
        return 0
    fi

    # All or nothing, so a hierarchy already in the ledger is never touched again. Without
    # mutations there is no way to take a duplicate back out.
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.textusenet_groups FINAL WHERE hierarchy = '$hier'")" != 0 ]; then
        return 0
    fi

    local expected
    expected="$(textusenet_expected_size "$item" "$hier")"
    [ "${expected:-0}" -gt 0 ] || { warn "$hier: archive.org states no size for this file"; return 1; }

    # The tarball plus two batches plus a margin, refused up front rather than part way through.
    local need free
    need=$(( expected + 2 * TEXTUSENET_BATCH_MB * 1024 * 1024 + 10 * 1000 * 1000 * 1000 ))
    free="$(df -B1 --output=avail "$WORK_DIR" | tail -1)"
    if [ "${free:-0}" -lt "$need" ]; then
        warn "$hier: needs $(numfmt --to=iec "$need") free, have $(numfmt --to=iec "${free:-0}"); skipping"
        return 1
    fi

    textusenet_download "$item" "$hier" "$tgz" "$expected" || return 1
    local got; got="$(stat -c%s "$tgz" 2>/dev/null || echo 0)"
    if [ "$got" != "$expected" ]; then
        warn "$hier: got $(numfmt --to=iec "$got") of $(numfmt --to=iec "$expected") - truncated, not parsing"
        return 1
    fi

    # Checkpoint and staging table, either resumed together or started together.
    local skip=0 staged=0
    mkdir -p "$ck"
    if [ -s "$ck/pos" ] && textusenet_table_exists "$stage"; then
        # A batch that was inserted but never acknowledged. Merges are stopped on the staging
        # table, so its parts are still there under their own names and can be dropped.
        local qid
        while read -r qid; do
            [ -n "$qid" ] && drop_parts_of "$stage" "$qid"
        done < "$ck/pending"
        : > "$ck/pending"
        read -r skip staged < "$ck/pos"
        local have; have="$(table_rows "$stage")"
        if [ "${have:-0}" != "$staged" ]; then
            warn "$hier: staging holds $(printf "%'d" "${have:-0}") rows and the checkpoint says $(printf "%'d" "$staged"); starting the hierarchy over"
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`" >/dev/null
            rm -rf "$ck"; mkdir -p "$ck"; skip=0; staged=0
        else
            log "$hier: resuming after $(printf "%'d" "$skip") members, $(printf "%'d" "$staged") rows staged"
        fi
    fi
    if [ "$skip" = 0 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`" >/dev/null
        create_staging textusenet_articles "$stage" >/dev/null
        rm -rf "$ck"; mkdir -p "$ck"
        : > "$ck/counts"; : > "$ck/pending"; printf '0 0\n' > "$ck/pos"
    fi
    # Kept still for the whole load: nothing reads this table until the move, and a part that
    # merges away cannot be dropped by the name the insert gave it.
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$stage\`" >/dev/null 2>&1 || true

    rm -rf "$work"; mkdir -p "$work"
    local kind f1 f2 f3 batches=0 failed=0 complete=0
    while IFS=$'\t' read -r kind f1 f2 f3; do
        case "$kind" in
        BATCH)
            local tsv="$f1" lines="$f2" members="$f3" qid rows actual
            actual="$(wc -l < "$tsv")"
            if [ "$actual" != "$lines" ]; then
                # More lines than articles means a value carried a raw newline and split its own
                # row - the fragments are the rows with the wrong number of columns, so name
                # them. This is how the folded-Newsgroups-header bug was found in rec.
                warn "$hier: batch $batches holds $actual lines but the parser counted $lines"
                local bad
                bad="$(awk -F'\t' 'NF != 14 {printf "    line %d has %d fields: %.100s\n", NR, NF, $0; if (++n >= 3) exit}' "$tsv" || true)"
                [ -z "$bad" ] || warn "$hier: fragments in batch $batches:
$bad"
                failed=1; break
            fi
            # A failed insert is retried; a wrong count is not. Object storage throws transient
            # errors, and over a hierarchy the size of rec it will: this load died on batch 12
            # with "Multipart upload failed with a transient error (InvalidPart)" after three
            # quarters of an hour. Abandoning a 408 GB hierarchy for that is wrong, so the batch
            # is undone by query id and inserted again. A count mismatch is the opposite case -
            # the rows are not what the parser produced, which is a bug in this code and not
            # something a second attempt can fix - so that still stops the hierarchy at once.
            local attempt=1 ok=0
            while [ "$attempt" -le 4 ]; do
                qid="tun-$hier-$batches-$attempt-$(date -u +%s%N)"
                printf '%s\n' "$qid" > "$ck/pending"
                # One part per gigabyte rather than per 256 MB. Merges are stopped on the
                # staging table while the load runs, so every part an insert flushes is a part
                # that stays until the compaction before the swap; rec made 2,791 of them.
                if ch_insert_file "$stage" "$tsv" TSV --query_id "$qid" \
                        --input_format_null_as_default 0 \
                        --min_insert_block_size_bytes 1000000000; then
                    rows="$(inserted_rows "$qid")"
                    if [ "${rows:-0}" = "$lines" ]; then ok=1; break; fi
                    warn "$hier: batch $batches parsed $lines articles but $rows rows arrived; undoing"
                    drop_parts_of "$stage" "$qid"
                    break
                fi
                warn "$hier: batch $batches failed to insert (attempt $attempt of 4)"
                drop_parts_of "$stage" "$qid"
                attempt=$((attempt + 1))
                [ "$attempt" -le 4 ] && sleep $((attempt * 20))
            done
            if [ "$ok" != 1 ]; then
                : > "$ck/pending"; failed=1; break
            fi
            # Durable only now: counts, then the mark, then the all-clear.
            cat "$tsv.counts" >> "$ck/counts"
            staged=$(( staged + rows ))
            printf '%s %s\n' "$members" "$staged" > "$ck/pos"
            : > "$ck/pending"
            # The .tsv goes last - its absence is what releases the converter.
            rm -f "$tsv.counts" "$tsv"
            batches=$((batches + 1))
            [ $((batches % 20)) = 0 ] && log "$hier: $(printf "%'d" "$staged") rows staged ($batches batches)"
            ;;
        DONE)
            complete=1
            ;;
        esac
    done < <(python3 "$DATASET_DIR/convert.py" "$tgz" "$hier" "$work" "$skip" \
                     "$(( TEXTUSENET_BATCH_MB * 1024 * 1024 ))" 2>"$work/.err")

    # `|| true` is load-bearing: common.sh sets `set -o pipefail`, grep exits 1 when it matches
    # nothing - the normal case - and that would take `set -e` with it.
    local err; err="$(grep -v '^groups=' "$work/.err" 2>/dev/null | tail -1 || true)"
    rm -rf "$work"

    if [ "$complete" != 1 ] || [ "$failed" != 0 ]; then
        warn "$hier: incomplete${err:+ ($err)}; $(printf "%'d" "$staged") rows staged and resumable"
        return 1
    fi

    # Three independent counts of the same thing before anything is published: what the loader
    # believes it staged, what the staging table actually holds, and what the per-group tallies
    # add up to.
    local have summed
    have="$(table_rows "$stage")"
    summed="$(awk -F'\t' '{s += $2} END {print s + 0}' "$ck/counts")"
    if [ "${have:-0}" != "$staged" ] || [ "$summed" != "$staged" ]; then
        warn "$hier: staged $staged rows, the table holds ${have:-0}, the tallies sum to $summed; not publishing"
        return 1
    fi

    textusenet_group_counts "$stage" "$ck/dbcounts.tsv"
    local ngroups; ngroups="$(grep -c . "$ck/dbcounts.tsv" || true)"

    # Counted before the swap: textusenet_finish removes the checkpoint directory.
    textusenet_finish "$hier" "$stage" "$ck" "$tgz" || return 1

    log "$hier: $(printf "%'d" "$staged") articles in $(printf "%'d" "${ngroups:-0}") groups"
    return 0
}
