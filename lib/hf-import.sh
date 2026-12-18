#!/usr/bin/env bash
# Loading a big Parquet dataset from Hugging Face, one file per unit, at a pinned revision.
#
#     source "$REPO_ROOT/lib/hf-import.sh"
#     HF_REPO=HuggingFaceFW/fineweb  HF_REVISION=<commit sha>
#     HF_FILES='^data/CC-MAIN-[^/]+/[^/]+\.parquet$'   # which files of the revision are the dataset
#     HF_DST=fineweb  HF_LEDGER=fineweb_files
#     HF_STRUCTURE='text String, id String, ...'      # the Parquet columns, declared, never inferred
#     HF_SELECT='... AS domain, url, ...'             # our columns, from those
#     HF_BLOCK_ROWS=262144                            # rows per inserted part
#     hf_plan; hf_run "$PAR"; hf_verify
#
# TWO LIMITS SHAPE THE FETCH. `/resolve/` allows 3,000 requests per five minutes per anonymous IP,
# and every range request a Parquet reader makes counts. So each file is resolved once, to the
# signed 302 target on cdn.hf.co (valid for an hour and not counted), and the writer reads that.
# Measured 2026-12-02: one 2.15 GB fineweb file in 11.7 s, ~185 MB/s on a single connection.
#
# A UNIT IS ONE FILE, AND ITS INSERT IS REPEATABLE. The insert carries the deduplication token
# '<table>:<revision>:<path>', and the table has a deduplication window (hf_prepare), so the server
# remembers every committed block as <token>_<n> and the same INSERT run again adds only the blocks
# that are missing. That requires the blocks to come out identically each time: one reading thread,
# one parsing thread, blocks cut by row count alone. The ledger row is written after the insert; a
# run that dies between the two finds the file still pending, inserts it again, and adds nothing.
# A file's row count comes from its Parquet footer, so the ledger and the table are measured
# independently, and hf_verify and the monitor compare them exactly.
#
# GATED REPOSITORIES. With HF_TOKEN set (config.env), the listing and the resolve requests carry
# it, and a gated repository the token's account has accepted reads like any other. The signed CDN
# URL a resolve redirects to needs no token. Unset, nothing is sent: public repositories never
# depended on it.
#
# SEVERAL REPOSITORIES INTO ONE TABLE. HF_PLAN names the plan file (default $STATE_DIR/files.txt);
# give each repository its own, and its own HF_REVISION. The ledger tells them apart by revision.

# hf_domain_sql <url column> -> SQL for the host without a leading 'www.'. domainWithoutWWW() gives ''
# for a fully qualified host with a trailing dot ('http://www.rom.on.ca./en' - 868,265 fineweb pages),
# so those fall back to the host cut out of the URL by hand, the dot dropped. The fallback takes any
# number of slashes after the scheme: 70 fineweb pages have URLs like 'https:////collectiony.com/',
# which got an empty domain when it required exactly two (fineweb's load predates the fix).
hf_domain_sql() {
    printf "if(domainWithoutWWW(%s) != '', domainWithoutWWW(%s), replaceRegexpOne(trimRight(extract(%s, '^[^:/?#]+:/+(?:[^@/?#]*@)?([^/:?#]+)'), '.'), '^www[.]', ''))" "$1" "$1" "$1"
}

# hf_auth: curl arguments for HF_TOKEN, one per line (none without a token)
hf_auth() { [ -z "${HF_TOKEN:-}" ] || printf '%s\n' -H "Authorization: Bearer $HF_TOKEN"; }

hf_prepare() {
    : "${HF_REPO:?}" "${HF_REVISION:?}" "${HF_FILES:?}" "${HF_DST:?}" "${HF_LEDGER:?}" "${HF_STRUCTURE:?}" "${HF_SELECT:?}"
    ch_query "ALTER TABLE \`$DB\`.\`$HF_DST\` MODIFY SETTING non_replicated_deduplication_window = 100000"
    # The writer's packed-parts default needs a restart to apply to tables created since 2026-12-02.
    ch_query "ALTER TABLE \`$DB\`.\`$HF_DST\` MODIFY SETTING min_bytes_for_full_part_storage = 1073741824"
}

# hf_plan: $STATE_DIR/files.txt, the dataset's files at the revision, sorted. Written once.
hf_plan() {
    local plan="${HF_PLAN:-$STATE_DIR/files.txt}" auth
    [ ! -s "$plan" ] || return 0
    mkdir -p "$WORK_DIR"
    mapfile -t auth < <(hf_auth)
    curl -sSf --retry 5 -m 300 ${auth[@]+"${auth[@]}"} "https://huggingface.co/api/datasets/$HF_REPO/revision/$HF_REVISION" -o "$WORK_DIR/revision.json" \
        || die "$HF_DST: could not list $HF_REPO at $HF_REVISION"
    python3 -I -c '
import json, re, sys
d = json.load(open(sys.argv[1]))
assert d["sha"] == sys.argv[2], "the API answered for " + d["sha"]
for s in sorted(x["rfilename"] for x in d["siblings"]):
    if re.search(sys.argv[3], s): print(s)' "$WORK_DIR/revision.json" "$HF_REVISION" "$HF_FILES" > "$plan.tmp" \
        || die "$HF_DST: could not read the file list"
    [ -s "$plan.tmp" ] || die "$HF_DST: no file of $HF_REPO matches $HF_FILES"
    mv "$plan.tmp" "$plan"
    log "$HF_DST: $(wc -l < "$plan") files at $HF_REPO@$HF_REVISION"
}

# hf_resolve <path> -> the signed CDN URL of the file (or the resolve URL itself if it is not redirected)
hf_resolve() {
    local u="https://huggingface.co/datasets/$HF_REPO/resolve/$HF_REVISION/$1" r n auth
    mapfile -t auth < <(hf_auth)
    for n in 1 2 3 4 5; do
        r="$(curl -sS -o /dev/null -m 60 ${auth[@]+"${auth[@]}"} -w '%{http_code} %{redirect_url}' "$u")" || r=""
        case "$r" in
            30[27]\ http*) printf '%s' "${r#* }"; return 0 ;;
            # Served directly, without a redirect, only to an anonymous request for a public file:
            # a reader handed this URL sends no token.
            200\ *) [ -z "${HF_TOKEN:-}" ] || return 1; printf '%s' "$u"; return 0 ;;
            429\ *) sleep 60 ;;
            *) sleep $(( n * 10 )) ;;
        esac
    done
    return 1
}

hf_token() { printf '%s:%s:%s' "$HF_DST" "$HF_REVISION" "$1"; }

# hf_load_file <path>
hf_load_file() {
    local path="$1" url rows have
    have="$(ch_query "SELECT count() FROM \`$DB\`.\`$HF_LEDGER\` WHERE path = '$path' AND revision = '$HF_REVISION'")" || return 1
    [ "$have" = 0 ] || return 0
    url="$(hf_resolve "$path")" || { warn "$HF_DST $path: could not resolve"; return 1; }
    case "$url" in *"'"*|*'\'*) warn "$HF_DST $path: unexpected characters in the CDN URL"; return 1 ;; esac
    rows="$(ch_query "SELECT count() FROM url('$url', Parquet, '$HF_STRUCTURE')")" || { warn "$HF_DST $path: could not read the footer"; return 1; }
    [ -n "$rows" ] && [ "$rows" -gt 0 ] || { warn "$HF_DST $path: the file has '${rows}' rows"; return 1; }
    ch_query "INSERT INTO \`$DB\`.\`$HF_DST\` SELECT $HF_SELECT FROM url('$url', Parquet, '$HF_STRUCTURE')
              SETTINGS max_threads = 1, max_parsing_threads = 1, max_insert_threads = 1, max_download_threads = 1,
                       input_format_parquet_preserve_order = 1,
                       min_insert_block_size_rows = ${HF_BLOCK_ROWS:?}, min_insert_block_size_bytes = 0,
                       insert_deduplicate = 1, insert_deduplication_token = '$(hf_token "$path")'" </dev/null \
        || { warn "$HF_DST $path: the insert failed; the next attempt adds what is missing"; return 1; }
    ch_query "INSERT INTO \`$DB\`.\`$HF_LEDGER\` (path, revision, rows, loaded_at) VALUES ('$path', '$HF_REVISION', $rows, now())" \
        || { warn "$HF_DST $path: inserted but not recorded; the next run repeats the insert, which adds nothing"; return 1; }
}

hf_load_file_retrying() {
    local n
    for n in 1 2 3 4; do
        hf_load_file "$1" && return 0
        warn "$HF_DST $1: attempt $n failed; retrying in $(( n * 60 )) s"
        sleep $(( n * 60 ))
    done
    return 1
}

# hf_run <parallel>: every planned file not in the ledger; non-zero if any is still missing after.
# A file named `stop` in the state dir ends the run after the files in flight.
hf_run() {
    local par="$1" plan="${HF_PLAN:-$STATE_DIR/files.txt}" path n_total n_left
    n_total="$(wc -l < "$plan")"
    ch_query "SELECT path FROM \`$DB\`.\`$HF_LEDGER\` WHERE revision = '$HF_REVISION' ORDER BY path FORMAT TSV" > "$WORK_DIR/loaded.txt" \
        || die "$HF_DST: could not read the ledger"
    comm -23 "$plan" "$WORK_DIR/loaded.txt" > "$WORK_DIR/pending.txt"
    n_left="$(wc -l < "$WORK_DIR/pending.txt")"
    log "$HF_DST: $n_total files, $(( n_total - n_left )) loaded, $n_left to go, $par at a time"
    while IFS= read -r path; do
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        [ ! -e "$STATE_DIR/stop" ] || { log "$HF_DST: stop file present; not starting more files"; break; }
        ( hf_load_file_retrying "$path" || warn "$HF_DST $path: gave up after four attempts" ) </dev/null &
    done < "$WORK_DIR/pending.txt"
    wait
    n_left="$(ch_query "SELECT $n_total - count() FROM \`$DB\`.\`$HF_LEDGER\` WHERE revision = '$HF_REVISION'")"
    [ "$n_left" = 0 ] || { warn "$HF_DST: $n_left of $n_total files not loaded"; return 1; }
}

# hf_verify [expected rows]: the ledger names every planned file once, and its sum is the table's count.
hf_verify() {
    local want="${1:-}" files dup ledger rows plan="${HF_PLAN:-$STATE_DIR/files.txt}"
    files="$(ch_query "SELECT uniqExact(path) FROM \`$DB\`.\`$HF_LEDGER\` WHERE revision = '$HF_REVISION'")"
    dup="$(ch_query "SELECT count() - uniqExact(path) FROM \`$DB\`.\`$HF_LEDGER\`")"
    ledger="$(ch_query "SELECT sum(rows) FROM \`$DB\`.\`$HF_LEDGER\`")"
    rows="$(table_rows "$HF_DST")"
    [ "$files" = "$(wc -l < "$plan")" ] || die "$HF_DST: the ledger has $files files, the plan $(wc -l < "$plan")"
    [ "$dup" = 0 ] || die "$HF_DST: $dup files are in the ledger twice"
    [ "$rows" = "$ledger" ] || die "$HF_DST: holds $rows rows, the ledger says $ledger"
    [ -z "$want" ] || [ "$rows" = "$want" ] || die "$HF_DST: holds $rows rows, Hugging Face states $want"
    log "$HF_DST: $(printf "%'d" "$rows") rows from $files files, matching the ledger${want:+ and Hugging Face}"
}
