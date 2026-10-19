# The text Usenet backup on the Internet Archive.
# https://archive.org/details/textusenet-backup_r  (and 29 sibling items)
#
# A news spool dumped in 2022: 1,914 hierarchy tarballs across 30 items, 0.98 TB compressed,
# roughly 1.6 billion articles. One file per article in a diablo/INN directory tree.
#
# DOWNLOAD, VERIFY THE SIZE, THEN PARSE - streaming was tried first and is wrong for this
# source. Reading the tarball straight off archive.org through tarfile works until the
# connection drops, and on this collection it drops often: repeated
# UNEXPECTED_EOF_WHILE_READING from both urllib and curl on the same file. The danger is that
# the failure is SILENT - a truncated gzip stream ends tarfile cleanly rather than raising - so
# a half-read hierarchy would look finished and every group in it would be recorded complete.
#
# So each tarball is fetched with wget --continue (resumable across the drops), checked against
# the size archive.org states in its item metadata, parsed locally, and deleted. A short file
# fails before a row is inserted. The cost is disk: the largest hierarchy is 408 GB and has to
# land somewhere, which is why populate declares the space it needs.
#
# convert.py still emits one TSV per newsgroup and this loader consumes them as they appear, so
# only one group's worth of TSV exists at a time on top of the tarball itself.
#
# A UNIT IS A NEWSGROUP, NOT A TARBALL. An all-or-nothing load of a 408 GB tarball would throw
# away a day's work on one network error. The ledger is keyed on (hierarchy, newsgroup), and a
# restart re-streams the tar - gzip cannot be seeked - but skips every group already recorded,
# inserting nothing twice.
#
# WHAT IS MISSING. The 30 items are named for the first letter of the hierarchy and the ones for
# a, c, e, g, h, n and u were never uploaded, so alt.*, comp.*, news.* and uk.* are absent
# entirely. See textusenet_articles.sql.

TEXTUSENET_ITEM_BASE="${TEXTUSENET_ITEM_BASE:-https://archive.org/download}"
# One hierarchy at a time by default: the parse is CPU-bound and the stream is the Internet
# Archive, which is a donation-funded service and not a CDN to hammer.
TEXTUSENET_JOBS="${TEXTUSENET_JOBS:-2}"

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

# textusenet_load_hierarchy <item> <hierarchy>
#
# Streams one tarball and loads it newsgroup by newsgroup. Returns 0 if the whole tarball was
# consumed, 1 if it failed part way - in which case whatever groups completed stay loaded and
# recorded, and the next run resumes from there.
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

# textusenet_load_hierarchy <item> <hierarchy>
textusenet_load_hierarchy() {
    local item="$1" hier="$2"
    local url="$TEXTUSENET_ITEM_BASE/$item/$hier.tar.gz"
    local tgz="$WORK_DIR/$hier.tar.gz"
    local work="$WORK_DIR/h-$hier" done_f="$WORK_DIR/done-$hier.txt"

    local expected got
    expected="$(textusenet_expected_size "$item" "$hier")"
    [ "${expected:-0}" -gt 0 ] || { warn "$hier: archive.org states no size for this file"; return 1; }

    # wget --continue, so the repeated connection drops resume instead of restarting. fetch()
    # already does exactly this and skips a file it has.
    if ! fetch "$url" "$tgz" 2>/dev/null; then
        warn "$hier: download failed"; rm -f "$tgz"; return 1
    fi
    got="$(stat -c%s "$tgz" 2>/dev/null || echo 0)"
    if [ "$got" != "$expected" ]; then
        warn "$hier: got $(numfmt --to=iec "$got") of $(numfmt --to=iec "$expected") - truncated, not parsing"
        rm -f "$tgz"; return 1
    fi

    rm -rf "$work"; mkdir -p "$work"
    ch_query "SELECT newsgroup FROM \`$DB\`.textusenet_groups FINAL WHERE hierarchy = '$hier'" \
        2>/dev/null | sort -u > "$done_f" || : > "$done_f"

    local groups=0 articles=0 failed=0 complete=0
    while IFS=$'\t' read -r group n undated nbytes; do
        [ -n "$group" ] || continue
        if [ "$group" = "__COMPLETE__" ]; then complete=1; continue; fi
        local tsv="$work/$group.tsv"
        [ -s "$tsv" ] || { rm -f "$tsv"; continue; }
        local qid rows
        qid="tun-$hier-$group-$(date -u +%s%N)"
        if ! ch_insert_file textusenet_articles "$tsv" TSV \
                --query_id "$qid" --input_format_null_as_default 0; then
            warn "$hier/$group: the insert failed"
            drop_parts_of textusenet_articles "$qid"; rm -f "$tsv"; failed=$((failed + 1)); continue
        fi
        rows="$(inserted_rows "$qid")"
        rm -f "$tsv"
        if [ "${rows:-0}" != "$n" ]; then
            warn "$hier/$group: parsed $n articles but $rows rows arrived; undoing"
            drop_parts_of textusenet_articles "$qid"; failed=$((failed + 1)); continue
        fi
        ch_query "INSERT INTO \`$DB\`.textusenet_groups
                  (hierarchy, newsgroup, articles, rows_loaded, undated, bytes, loaded_at)
                  VALUES ('$hier', '$group', $n, $rows, ${undated:-0}, ${nbytes:-0}, now())" >/dev/null
        groups=$((groups + 1)); articles=$((articles + rows))
    done < <(python3 "$DATASET_DIR/convert.py" "$tgz" "$hier" "$work" "$done_f" 2>"$work/.err")

    # `|| true` is load-bearing: common.sh sets `set -o pipefail`, grep exits 1 when it matches
    # nothing - the normal case - and that would take `set -e` with it one line before the
    # function decides the hierarchy succeeded.
    local err; err="$(grep -v '^skipped_groups=' "$work/.err" 2>/dev/null | tail -1 || true)"
    rm -rf "$work" "$done_f" "$tgz"

    if [ "$complete" = 1 ] && [ "$failed" = 0 ]; then
        log "$hier: $(printf "%'d" "$groups") groups, $(printf "%'d" "$articles") articles"
        return 0
    fi
    warn "$hier: incomplete${err:+ ($err)}"
    return 1
}
