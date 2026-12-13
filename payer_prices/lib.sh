# Payer price transparency (Transparency in Coverage), phase 1: the insurers' tables of contents.
#
# Every health insurer publishes, monthly, "tables of contents" naming each plan and the
# in-network rate files and allowed amounts files that price it. Those files are tens to hundreds of
# terabytes a month and are loaded by later phases; this collects the indexes - every one, every
# edition, in full - and catalogues the files they point to, with their sizes. It is cheap, and it
# is urgent: Anthem keeps only the current month online, and from April 2027 the rule changes to
# quarterly network-level files (CMS-9882), so the plan-level indexes of before then exist only
# if someone keeps them.
#
# A source is one insurer's publication point. Each has a discovery step - pp_discover_<kind> -
# that names the current edition (the insurer's date for it) and the documents to fetch:
#
#   uhc                one JSON API listing every blob with its size; 68,757 index files for 2026-11
#   anthem             one gzipped index for everything, <date>_anthem_index.json.gz (11.5 GB)
#   aetna_<brand>      latest_metadata.json per brand on HealthSparq: Aetna's own format, a file list
#   cigna              latest.json -> a zip of five indexes (Cigna and four partner plans)
#   hcsc_<state>       one index per state on the 20th, for five Blue Cross Blue Shield plans
#   centene            the indexes linked from centene.com/price-transparency-files.html
#
# Not collected, and why, is in the README: Humana (a bot wall), Kaiser (an SSO hop), Molina
# and the long tail of Blues plans and administrators (not yet found or not yet written).
#
# A unit of work is (source, edition), run daily: discovery is a few requests, and a unit whose
# edition is already in payer_prices_indexes - the ledger, written last - is skipped. A unit that
# died half way left rows in the other tables and none in the ledger; they are deleted before it is
# collected again. Sort keys lead with (source, edition), so the delete reads only that unit.

PP_UA="${PP_UA:-ClickHouse public datasets (datasets@clickhouse.com; payer price transparency)}"
export PP_UA
PP_JOBS="${PP_JOBS:-16}"          # index documents downloaded at once (UnitedHealthcare's are small)
PP_HEAD_JOBS="${PP_HEAD_JOBS:-16}" # HEAD requests at once when sizing files
PP_SOURCES="${PP_SOURCES:-uhc anthem aetna_alicsi aetna_alicfi aetna_asa cigna hcsc_illinois hcsc_texas hcsc_oklahoma hcsc_new_mexico hcsc_montana centene}"

pp_py() { python3 -I "$DATASET_DIR/toc.py" "$@"; }
pp_curl() { curl -fsSL --retry 4 --retry-delay 10 --connect-timeout 30 -A "$PP_UA" "$@"; }

# Each pp_discover_* writes <dir>/docs.tsv - url<TAB>member - and prints the edition (YYYY-MM-DD).
# A member is a name inside a zip; plain documents have none.

pp_discover_uhc() {
    local dir="$1"
    pp_curl --max-time 1800 -o "$dir/blobs.json" https://transparency-in-coverage.uhc.com/api/v1/uhc/blobs/ || return 1
    local edition
    edition="$(pp_py uhc "$dir/blobs.json" "$dir/index_urls.txt" "$dir/listing.tsv")" || return 1
    awk '{ print $0 "\t" }' "$dir/index_urls.txt" > "$dir/docs.tsv"
    echo "$edition"
}

pp_discover_anthem() {
    local dir="$1" d url
    # Dated the 1st; only the current month is kept. Asked for this month and, early in a month
    # before the new one is up, the last.
    for d in "$(date -u +%Y-%m-01)" "$(date -u -d "$(date -u +%Y-%m-01) -1 month" +%Y-%m-01)"; do
        url="https://antm-pt-prod-dataz-nogbd-nophi-us-east1.s3.amazonaws.com/anthem/${d}_anthem_index.json.gz"
        if curl -fsSI --max-time 60 -A "$PP_UA" "$url" >/dev/null 2>&1; then
            printf '%s\t\n' "$url" > "$dir/docs.tsv"
            echo "$d"; return 0
        fi
    done
    return 1
}

pp_discover_aetna() {
    local dir="$1" brand="$2" url edition
    url="https://mrf.healthsparq.com/aetnacvs-egress.nophi.kyruushsq.com/prd/mrf/AETNACVS_I/$brand/latest_metadata.json"
    pp_curl --max-time 600 -o "$dir/meta.json" "$url" || return 1
    # The edition is the date its files are filed under: <date>/inNetworkRates/...
    edition="$(grep -o '"filePath": *"[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]/' "$dir/meta.json" | grep -o '[0-9-]\{10\}' | sort | tail -n 1)"
    [ -n "$edition" ] || return 1
    printf '%s\t\n' "$url" > "$dir/docs.tsv"
    echo "$edition"
}

pp_discover_cigna() {
    local dir="$1" zip name edition
    pp_curl --max-time 120 -o "$dir/latest.json" https://www.cigna.com/static/mrf/latest.json || return 1
    zip="$(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
for m in d.get("mrfs", []):
    for f in m.get("files", []):
        if m.get("kind") == "TOC" and f.get("url", "").split("?")[0].endswith(".zip"):
            print(f["url"]); sys.exit()' "$dir/latest.json")"
    [ -n "$zip" ] || return 1
    name="$(basename "${zip%%\?*}")"
    edition="${name:0:10}"
    [[ "$edition" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    # The zip's members are the documents; it is downloaded once here and read in place.
    pp_curl --max-time 1800 -o "$dir/toc.zip" "$zip" || return 1
    python3 -I -c '
import sys, zipfile
for i in zipfile.ZipFile(sys.argv[1]).infolist():
    if i.filename.endswith(".json") and not i.filename.startswith("__MACOSX"):
        print(sys.argv[2] + "\t" + i.filename)' "$dir/toc.zip" "$zip" > "$dir/docs.tsv"
    echo "$edition"
}

pp_discover_hcsc() {
    local dir="$1" state="$2" d url
    # Dated the 20th; the current month's once it is up, otherwise the last.
    for d in "$(date -u +%Y-%m-20)" "$(date -u -d "$(date -u +%Y-%m-01) -1 month" +%Y-%m-20)"; do
        url="https://app0004702110a5prdnc868.blob.core.windows.net/toc/${d}_Blue-Cross-and-Blue-Shield-of-${state}_index.json"
        if curl -fsSI --max-time 60 -A "$PP_UA" "$url" >/dev/null 2>&1; then
            printf '%s\t\n' "$url" > "$dir/docs.tsv"
            echo "$d"; return 0
        fi
    done
    return 1
}

pp_discover_centene() {
    local dir="$1" edition
    pp_curl --max-time 120 -o "$dir/page.html" https://www.centene.com/price-transparency-files.html || return 1
    grep -oE '/content/dam/centene/Centene%20Corporate/json/DOCUMENT/[0-9]{4}-[0-9]{2}-[0-9]{2}_[^"]*index[^"]*\.json' \
        "$dir/page.html" | sort -u > "$dir/paths.txt"
    edition="$(grep -oE 'DOCUMENT/[0-9]{4}-[0-9]{2}-[0-9]{2}' "$dir/paths.txt" | cut -d/ -f2 | sort | tail -n 1)"
    [ -n "$edition" ] || return 1
    # The page can list last month's beside this month's; an edition is one date's indexes.
    grep "DOCUMENT/${edition}_" "$dir/paths.txt" | awk '{ print "https://www.centene.com" $0 "\t" }' > "$dir/docs.tsv"
    echo "$edition"
}

pp_discover() {
    local source="$1" dir="$2"
    case "$source" in
        uhc)           pp_discover_uhc "$dir" ;;
        anthem)        pp_discover_anthem "$dir" ;;
        aetna_alicsi)  pp_discover_aetna "$dir" ALICSI ;;
        aetna_alicfi)  pp_discover_aetna "$dir" ALICFI ;;
        aetna_asa)     pp_discover_aetna "$dir" ASA ;;
        cigna)         pp_discover_cigna "$dir" ;;
        hcsc_illinois) pp_discover_hcsc "$dir" Illinois ;;
        hcsc_texas)    pp_discover_hcsc "$dir" Texas ;;
        hcsc_oklahoma) pp_discover_hcsc "$dir" Oklahoma ;;
        hcsc_new_mexico) pp_discover_hcsc "$dir" New-Mexico ;;
        hcsc_montana)  pp_discover_hcsc "$dir" Montana ;;
        centene)       pp_discover_centene "$dir" ;;
        *) die "unknown source $source" ;;
    esac
}

pp_have() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.payer_prices_indexes WHERE source = '$1' AND edition = '$2'")" != 0 ]
}

# pp_fetch_doc <url> <out> - one index document
pp_fetch_doc() {
    curl -fsSL --retry 4 --retry-delay 10 --connect-timeout 30 --max-time 14400 -A "$PP_UA" -o "$2" "$1"
}

# pp_collect <source> - discover, and collect the edition if it is new
pp_collect() {
    local source="$1" dir edition docs n t
    dir="$WORK_DIR/$source"
    rm -rf "$dir"; mkdir -p "$dir/docs"
    if ! edition="$(pp_discover "$source" "$dir")"; then
        warn "$source: discovery failed; nothing collected"
        return 1
    fi
    if pp_have "$source" "$edition"; then
        log "$source: edition $edition is already collected"
        rm -rf "$dir"; return 0
    fi
    n="$(grep -c . "$dir/docs.tsv")"
    [ "$n" -gt 0 ] || { warn "$source: edition $edition lists no documents"; return 1; }
    log "$source: collecting edition $edition, $n document(s)"

    # Download: plain documents to docs/<n>; zip members are read from the zip discovery kept.
    awk -F'\t' -v d="$dir/docs" '{ print $1 "\t" $2 "\t" d "/" NR }' "$dir/docs.tsv" > "$dir/plan.tsv"
    export -f pp_fetch_doc; export PP_UA
    PP_FAILED="$dir/failed.txt"; export PP_FAILED
    awk -F'\t' '$2 == "" { print $1; print $3 }' "$dir/plan.tsv" \
        | xargs -r -d '\n' -n 2 -P "$PP_JOBS" bash -c 'pp_fetch_doc "$1" "$2" || echo "$1" >> "$PP_FAILED"' _
    if [ -s "$dir/failed.txt" ]; then
        warn "$source: $(wc -l < "$dir/failed.txt") of $n documents could not be downloaded, e.g. $(head -n 1 "$dir/failed.txt"); not recording a partial edition"
        return 1
    fi
    t="$(date -u '+%F %T')"
    local raw="raw/$DATASET/$source/$edition.tar.zst"
    awk -F'\t' -v t="$t" -v z="$dir/toc.zip" '{ print $1 "\t" $2 "\t" ($2 == "" ? $3 : z) "\t" t }' "$dir/plan.tsv" > "$dir/parse.tsv"

    # Rows of an earlier attempt at this unit that did not reach the ledger.
    local tbl
    for tbl in payer_prices_toc payer_prices_plans payer_prices_files; do
        if [ "$(ch_query "SELECT count() FROM \`$DB\`.$tbl WHERE source = '$source' AND edition = '$edition'")" != 0 ]; then
            log "$source $edition: deleting the rows of an unfinished attempt from $tbl"
            ch_query "DELETE FROM \`$DB\`.$tbl WHERE source = '$source' AND edition = '$edition'"
        fi
    done

    : > "$dir/toc.tsv"; : > "$dir/plans.tsv"; : > "$dir/indexes.jsonl"
    pp_py parse-many "$source" "$edition" "$dir/parse.tsv" "$raw" "$dir/toc.tsv" "$dir/plans.tsv" "$dir/indexes.jsonl" "$dir/signed.tsv" \
        || { warn "$source: parsing failed"; return 1; }
    local bad
    bad="$(python3 -I -c 'import json,sys; print(sum(1 for l in open(sys.argv[1]) if json.loads(l)["error"]))' "$dir/indexes.jsonl")"
    [ "$bad" = 0 ] || warn "$source $edition: $bad document(s) could not be read to the end; recorded with their error"
    pp_py files "$source" "$edition" "$dir/toc.tsv" "$( [ -s "$dir/listing.tsv" ] && echo "$dir/listing.tsv" || echo - )" \
        "$dir/files.tsv" "$PP_HEAD_JOBS" "$dir/signed.tsv" || { warn "$source: sizing the files failed"; return 1; }

    # The documents as downloaded, one archive per unit, before anything is recorded.
    if r2_configured; then
        tar -C "$dir" -cf - docs $( [ -s "$dir/toc.zip" ] && echo toc.zip ) $( [ -s "$dir/blobs.json" ] && echo blobs.json ) \
            $( [ -s "$dir/meta.json" ] && echo meta.json ) $( [ -s "$dir/latest.json" ] && echo latest.json ) \
            | zstd -q -T8 -3 > "$dir/raw.tar.zst" \
            && r2_upload "$dir/raw.tar.zst" "$raw" \
            || { warn "$source: could not mirror the documents to $raw"; return 1; }
        rm -f "$dir/raw.tar.zst"
    fi

    pp_insert payer_prices_toc "$dir/toc.tsv" || return 1
    pp_insert payer_prices_plans "$dir/plans.tsv" || return 1
    pp_insert payer_prices_files "$dir/files.tsv" || return 1
    local want got tbl2 f
    for tbl2 in payer_prices_toc:toc payer_prices_plans:plans payer_prices_files:files; do
        f="$dir/${tbl2#*:}.tsv"
        want="$(wc -l < "$f")"
        got="$(ch_query "SELECT count() FROM \`$DB\`.${tbl2%%:*} WHERE source = '$source' AND edition = '$edition'")"
        [ "$want" = "$got" ] || { warn "$source $edition: ${tbl2%%:*} has $got rows, the files $want; not recording the edition"; return 1; }
    done
    ch --query "INSERT INTO \`$DB\`.payer_prices_indexes FORMAT JSONEachRow" < "$dir/indexes.jsonl" \
        || { warn "$source: could not write the ledger"; return 1; }
    log "$source $edition: $n documents, $(wc -l < "$dir/toc.tsv") file references, $(wc -l < "$dir/plans.tsv") plans, $(wc -l < "$dir/files.tsv") distinct files"
    rm -rf "$dir"
}

pp_insert() {
    [ -s "$2" ] || return 0
    ch --max_insert_threads 2 --query "INSERT INTO \`$DB\`.$1 FORMAT TabSeparated" < "$2" \
        || { warn "could not insert into $1"; return 1; }
}

pp_run() {
    local s failed=0
    # Added 2026-11-29, after the table was first created: the rate loader needs a URL that
    # downloads each file, and for a signed link that is not file_key.
    ch_query "ALTER TABLE \`$DB\`.payer_prices_files ADD COLUMN IF NOT EXISTS download_url String" >/dev/null
    for s in $PP_SOURCES; do
        pp_collect "$s" || failed=$((failed + 1))
    done
    [ "$failed" = 0 ] || die "$failed source(s) failed; the rest are recorded (rerun to retry)"
    log "done"
}

# ----------------------------------------------------------------------------------------------
# Phase 2: the in-network rate files themselves.
#
# tic2tsv (C, compiled on first use) streams one file - curl | gzip -dcf | tic2tsv - into three
# concurrent INSERTs through named pipes, so a file of hundreds of gigabytes of JSON never touches
# the disk. A unit is one file of one source's edition; payer_prices_rate_files is the ledger,
# written last. The rows of a unit that died are found by file_id, which leads every sort key, and
# deleted before it is loaded again - not dropped by part name, because a big file takes long
# enough for its first parts to be merged away before it fails.
#
# Every in-network file of a source's latest edition is loaded: each edition is a full snapshot.
# PP_RATE_SOURCES chooses the sources; the large insurers need a fleet and are not on by default.

PP_RATE_SOURCES="${PP_RATE_SOURCES:-centene cigna}"
PP_RATE_JOBS="${PP_RATE_JOBS:-2}"   # files at once: three inserts each, on a writer whose memory every session shares

pp_tic2tsv() {
    local bin="$WORK_DIR/tic2tsv" src="$DATASET_DIR/tic2tsv.c"
    if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
        gcc -O2 -o "$bin.$$" "$src" && mv -f "$bin.$$" "$bin" || die "could not compile tic2tsv"
    fi
    echo "$bin"
}

pp_file_id() {
    python3 -I -c 'import hashlib,sys; print(int.from_bytes(hashlib.sha256("\0".join(sys.argv[1:4]).encode()).digest()[:8], "big"))' "$1" "$2" "$3"
}

pp_rate_undo() {
    local fid="$1" tbl
    for tbl in payer_prices_items payer_prices_rates payer_prices_providers; do
        if [ "$(ch_query "SELECT count() FROM \`$DB\`.$tbl WHERE file_id = $fid")" != 0 ]; then
            ch_query "DELETE FROM \`$DB\`.$tbl WHERE file_id = $fid" || warn "could not delete file $fid from $tbl"
        fi
    done
}

# pp_rate_file <source> <edition> <file_key> - one unit
pp_rate_file() {
    local source="$1" edition="$2" key="$3" fid url dir bin t0 t1 st i1 i2 i3
    fid="$(pp_file_id "$source" "$edition" "$key")"
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.payer_prices_rate_files WHERE source = '$source' AND edition = '$edition' AND file_key = {k:String}" --param_k="$key")" != 0 ]; then
        return 0
    fi
    url="$(ch_query "SELECT any(if(download_url != '', download_url, file_key)) FROM \`$DB\`.payer_prices_files WHERE source = '$source' AND edition = '$edition' AND file_key = {k:String}" --param_k="$key")"
    [ -n "$url" ] || { warn "$key: not in payer_prices_files"; return 1; }
    pp_rate_undo "$fid"
    bin="$(pp_tic2tsv)"
    dir="$WORK_DIR/rates/$fid"
    rm -rf "$dir"; mkdir -p "$dir"
    mkfifo "$dir/items" "$dir/rates" "$dir/providers"
    local ins=(--max_insert_threads 1 --min_insert_block_size_rows 1048576 --min_insert_block_size_bytes 268435456)
    ch "${ins[@]}" --query "INSERT INTO \`$DB\`.payer_prices_items FORMAT TabSeparated" < "$dir/items" 2>"$dir/items.err" & local p1=$!
    ch "${ins[@]}" --query "INSERT INTO \`$DB\`.payer_prices_rates FORMAT TabSeparated" < "$dir/rates" 2>"$dir/rates.err" & local p2=$!
    ch "${ins[@]}" --query "INSERT INTO \`$DB\`.payer_prices_providers FORMAT TabSeparated" < "$dir/providers" 2>"$dir/providers.err" & local p3=$!
    t0="$(date +%s)"
    set +e
    curl -fsSL --retry 4 --retry-delay 10 --connect-timeout 30 --speed-limit 10000 --speed-time 600 -A "$PP_UA" \
            --write-out '%{stderr}http=%{http_code}\n' "$url" 2>"$dir/curl.err" \
        | python3 -I -c '
import hashlib, sys
h = hashlib.sha256(); n = 0
out = sys.stdout.buffer
for chunk in iter(lambda: sys.stdin.buffer.read(1 << 20), b""):
    h.update(chunk); n += len(chunk); out.write(chunk)
out.flush()
open(sys.argv[1], "w").write(f"{h.hexdigest()} {n}\n")' "$dir/digest" \
        | gzip -dcf \
        | "$bin" "$fid" "$dir/items" "$dir/rates" "$dir/providers" "$dir/summary.json" 2>"$dir/parse.err"
    st=("${PIPESTATUS[@]}")
    wait $p1; i1=$?; wait $p2; i2=$?; wait $p3; i3=$?
    set -e
    t1="$(date +%s)"
    # A link the insurer's own index points to that answers 403, 404 or 410 is a dead link - its
    # fault, like a truncated file: recorded with the status as the error and no rows, not retried
    # every day. (Cigna's 2026-11 index lists an MVP Health Care file that answers 404.)
    local http dead=""
    http="$(grep -o 'http=[0-9]*' "$dir/curl.err" 2>/dev/null | tail -n 1 | cut -d= -f2)"
    if [ "${st[0]}" = 22 ] && [[ "$http" =~ ^(403|404|410)$ ]]; then
        dead="HTTP $http: the index points to a file the server does not have"
        pp_rate_undo "$fid"
    fi
    # Likewise a link to a host that does not exist, which DNS answers definitively: Centene's
    # 2026-12 index lists a QualChoice file at https://test.com/..., a placeholder - test.com has
    # no address. curl says 6 for that and for a resolver that is down, so ask the resolver: no
    # such name or no address is the link's fault; a temporary failure is ours to retry.
    if [ -z "$dead" ] && [ "${st[0]}" = 6 ]; then
        local host
        host="$(python3 -I -c 'import sys, urllib.parse; print(urllib.parse.urlsplit(sys.argv[1]).hostname or "")' "$url")"
        if [ -n "$host" ] && python3 -I -c '
import socket, sys
try:
    socket.getaddrinfo(sys.argv[1], 443)
except socket.gaierror as e:
    sys.exit(0 if e.errno in (socket.EAI_NONAME, getattr(socket, "EAI_NODATA", -5)) else 1)
sys.exit(1)' "$host"; then
            dead="host $host does not resolve: the index points to a server that does not exist"
            pp_rate_undo "$fid"
        fi
    fi
    # curl, the digest or gzip failing is a download that did not complete: ours to retry.
    if [ -z "$dead" ] && { [ "${st[0]}" != 0 ] || [ "${st[1]}" != 0 ] || { [ "${st[2]}" != 0 ] && [ "${st[3]}" != 3 ]; }; }; then
        warn "$key: the stream broke (curl ${st[0]}, digest ${st[1]}, gzip ${st[2]}, tic2tsv ${st[3]}): $(tail -c 300 "$dir/parse.err" | tr "\n" " ") $(cat "$dir"/*.err 2>/dev/null | grep -o "Code: [0-9]*[^(]*" | head -n 1); will retry next run"
        pp_rate_undo "$fid"; rm -rf "$dir"; return 1
    fi
    if [ "${st[3]}" != 0 ] && [ "${st[3]}" != 3 ]; then
        warn "$key: tic2tsv failed (exit ${st[3]}): $(tail -c 300 "$dir/parse.err")"
        pp_rate_undo "$fid"; rm -rf "$dir"; return 1
    fi
    local want_i want_r want_p
    read -r want_i want_r want_p < <(python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["items"], m["prices"], m["provider_groups"])' "$dir/summary.json")
    # An insert that received nothing fails with "No data to insert"; that is only an error when
    # the parser wrote rows for it.
    if { [ "$i1" != 0 ] && [ "$want_i" != 0 ]; } || { [ "$i2" != 0 ] && [ "$want_r" != 0 ]; } || { [ "$i3" != 0 ] && [ "$want_p" != 0 ]; }; then
        warn "$key: an insert failed: $(cat "$dir"/*.err | tail -c 400)"
        pp_rate_undo "$fid"; rm -rf "$dir"; return 1
    fi
    if [ "${st[3]}" = 3 ]; then
        # The file's fault - invalid or truncated JSON: recorded with its error and no rows.
        pp_rate_undo "$fid"
    else
        local got_i got_r got_p
        got_i="$(ch_query "SELECT count() FROM \`$DB\`.payer_prices_items WHERE file_id = $fid")"
        got_r="$(ch_query "SELECT count() FROM \`$DB\`.payer_prices_rates WHERE file_id = $fid")"
        got_p="$(ch_query "SELECT count() FROM \`$DB\`.payer_prices_providers WHERE file_id = $fid")"
        if [ "$got_i" != "$want_i" ] || [ "$got_r" != "$want_r" ] || [ "$got_p" != "$want_p" ]; then
            warn "$key: wrote $got_i/$got_r/$got_p rows, the parser $want_i/$want_r/$want_p; undoing it"
            pp_rate_undo "$fid"; rm -rf "$dir"; return 1
        fi
    fi
    python3 -I -c '
import json, sys, datetime
m = json.load(open(sys.argv[1]))
src, ed, key, fid, digest, secs, dead = sys.argv[2:9]
if dead:
    m["error"] = dead
sha, nbytes = (digest.split() + ["", "0"])[:2]
row = {k: m[k] for k in ("reporting_entity_name", "reporting_entity_type", "plan_name", "plan_id_type",
       "plan_id", "plan_market_type", "last_updated_on", "version", "header_extra", "items", "rates",
       "prices", "provider_groups", "provider_references", "json_bytes", "error")}
if m["error"]:
    for k in ("items", "rates", "prices", "provider_groups", "provider_references"):
        row[k] = 0
row.update(source=src, edition=ed, file_key=key, file_id=int(fid), file_name=key.rstrip("/").rsplit("/", 1)[-1],
           bytes=int(nbytes), sha256=sha, seconds=float(secs),
           loaded_at=datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S"))
print(json.dumps(row))' "$dir/summary.json" "$source" "$edition" "$key" "$fid" "$(cat "$dir/digest" 2>/dev/null)" "$((t1 - t0))" "$dead" \
        > "$dir/ledger.json"
    ch --query "INSERT INTO \`$DB\`.payer_prices_rate_files FORMAT JSONEachRow" < "$dir/ledger.json" \
        || { warn "$key: could not write the ledger row"; rm -rf "$dir"; return 1; }
    log "$key: $(python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["items"], "items,", m["prices"], "prices,", m["provider_groups"], "provider groups,", round(m["json_bytes"]/1e9, 2), "GB of JSON", ("- " + (sys.argv[2] or m["error"])) if (sys.argv[2] or m["error"]) else "")' "$dir/summary.json" "$dead") in $((t1 - t0)) s"
    rm -rf "$dir"
}

# pp_rates_run <worker script> - every pending in-network file of the latest edition of each source
pp_rates_run() {
    local script="$1" s edition queue="$WORK_DIR/rates-queue.tsv" n failed
    : > "$queue"
    for s in $PP_RATE_SOURCES; do
        edition="$(ch_query "SELECT max(edition) FROM \`$DB\`.payer_prices_indexes WHERE source = '$s'")"
        [ "$edition" != "1970-01-01" ] || { warn "$s: no edition collected yet"; continue; }
        ch_query "
            SELECT '$s', '$edition', file_key FROM \`$DB\`.payer_prices_files
            WHERE source = '$s' AND edition = '$edition' AND file_type = 'in_network'
              AND file_key NOT IN (SELECT file_key FROM \`$DB\`.payer_prices_rate_files WHERE source = '$s' AND edition = '$edition')
            ORDER BY bytes DESC FORMAT TSVRaw" >> "$queue"
    done
    if [ -n "${PP_RATE_LIMIT:-}" ]; then          # smoke tests only: the first N files
        head -n "$PP_RATE_LIMIT" "$queue" > "$queue.limit"; mv "$queue.limit" "$queue"
    fi
    n="$(wc -l < "$queue")"
    log "rates: $n pending file(s) in $PP_RATE_SOURCES, $PP_RATE_JOBS at once"
    [ "$n" != 0 ] || return 0
    pp_tic2tsv >/dev/null
    : > "$WORK_DIR/rates-failed.txt"
    PP_FAILED_LIST="$WORK_DIR/rates-failed.txt"; export PP_FAILED_LIST
    tr '\t' '\n' < "$queue" | DATASETS_NO_LOCK=1 xargs -r -d '\n' -n 3 -P "$PP_RATE_JOBS" \
        sh -c '"$0" --file "$1" "$2" "$3" || echo "$3" >> "$PP_FAILED_LIST"' "$script"
    failed="$(wc -l < "$WORK_DIR/rates-failed.txt")"
    [ "$failed" = 0 ] || die "$failed file(s) failed to load; rerun to retry them"
    log "rates: done"
}
