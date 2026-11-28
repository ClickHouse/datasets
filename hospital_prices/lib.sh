# Hospital price transparency: every US hospital's machine-readable file of standard charges.
#
# There is no central copy. Each hospital publishes its own file on its own website and, since
# 2024, a cms-hpt.txt at the root of that website pointing to it (45 CFR 180.50(d)(6)). CMS ran
# a list of the files' URLs in its Provider Data Catalog and has withdrawn it. So a run is a crawl:
#
#   1. seeds   - the websites to ask: two public lists of hospital sites (TPAFS/transparency-data,
#                Apache-2.0, 2023; anonymous's cms-hpt-tracker, a domain per CMS-listed hospital,
#                2026) and every host this dataset has seen in earlier runs.
#   2. crawl   - GET /cms-hpt.txt from each, HP_CRAWL_JOBS at once; the answers go to
#                hospital_prices_domains and the entries to hospital_prices_locations.
#   3. load    - every distinct mrf-url, one host at a time per worker and HP_JOBS workers:
#                a conditional GET (If-None-Match / If-Modified-Since from the last fetch of that
#                URL), and if the content is new, mrf.py turns it into rows of
#                hospital_prices_charges and a row of hospital_prices_files.
#
# A unit of work is one URL. What is pending is worked out from the tables on every run, so a run
# can be killed and rerun at any point: a run date whose crawl is already in
# hospital_prices_domains is not crawled again, a URL with a fetch row for this run date is not
# fetched again, and content whose file_id is in hospital_prices_files is not loaded again.
#
# Duplicates: the charges insert of a file has the query id hospital_prices-<file_id>, and its
# parts are dropped by name before the insert and after a failed one; the ledger row is written
# after the insert and only if written_rows matches what the parser produced. A run that dies
# between the two is undone by the next one before it loads the file again.
#
# Politeness: one request at a time per host, an honest User-Agent, and the files are fetched at
# most once a run - with a conditional GET, so an unchanged file costs a 304 where the server
# supports it. Hospitals are required to publish these files for exactly this purpose.

HP_UA="${HP_UA:-ClickHouse public datasets (datasets@clickhouse.com; hospital price transparency)}"
HP_JOBS="${HP_JOBS:-8}"                     # hosts loaded at once
HP_CRAWL_JOBS="${HP_CRAWL_JOBS:-32}"        # cms-hpt.txt requests at once (each to its own host)
HP_FILE_TIMEOUT="${HP_FILE_TIMEOUT:-14400}" # seconds for one file; the largest are ~40 GB
HP_MIRROR="${HP_MIRROR:-1}"                 # keep a zstd copy of every new file in raw/hospital_prices/
HP_TPAFS_URL="${HP_TPAFS_URL:-https://raw.githubusercontent.com/TPAFS/transparency-data/main/price_transparency/hospitals/machine_readable_links.csv}"
HP_TRACKER_URL="${HP_TRACKER_URL:-https://raw.githubusercontent.com/anthonyisnotadev/cms-hpt-tracker/main/cms_data/hpt/domains.json}"
HP_RUN_DATE="${HP_RUN_DATE:-$(date -u +%F)}"

HP_CHARGE_COLUMNS="file_id, hospital_name, state, last_updated_on, line, record_type, description, code, code_type, codes, modifiers, setting, billing_class, drug_unit, drug_type, gross_charge, discounted_cash, minimum, maximum, payer_name, plan_name, negotiated_dollar, negotiated_percentage, negotiated_algorithm, methodology, estimated_amount, median_amount, percentile_10, percentile_90, count, additional_generic_notes, additional_payer_notes, extra"

hp_py() { python3 -I "$DATASET_DIR/$1" "${@:2}"; }

# hp_ca_bundle -> path of the CA bundle curl verifies against: the system's, plus extra-roots.pem.
#
# GoDaddy issues certificates from a root it created in August 2025, "GoDaddy TLS Root CA - R1",
# which Ubuntu's ca-certificates 20260816 does not carry yet. Hospital file vendors on it
# (apps.para-hcfs.com, 285 files on 2026-11-27) fail verification with "self-signed certificate
# in certificate chain" - a gap in our trust store, not a bad server. extra-roots.pem is that
# root as GoDaddy publishes it (https://certs.godaddy.com/repository/gd_tls_root-r1.crt.pem,
# SHA-256 25:CF:3D:A8:E9:B9:7A:DD:BF:92:54:3C:2B:82:52:7C:8A:4E:2C:FF:20:62:A6:48:30:40:D4:B6:4A:CE:71:9F).
# Verification stays on; drop the file once the system bundle has the root.
hp_ca_bundle() {
    local b="$STATE_DIR/ca-bundle.pem" sys=/etc/ssl/certs/ca-certificates.crt
    if [ ! -s "$b" ] || [ "$DATASET_DIR/extra-roots.pem" -nt "$b" ] || [ "$sys" -nt "$b" ]; then
        mkdir -p "$STATE_DIR"
        cat "$sys" "$DATASET_DIR/extra-roots.pem" > "$b.$$" && mv -f "$b.$$" "$b"
    fi
    echo "$b"
}

hp_run_dir() { echo "$STATE_DIR/runs/$HP_RUN_DATE"; }

# hp_seeds <dir> -> writes <dir>/seeds.txt
hp_seeds() {
    local dir="$1"
    mkdir -p "$dir"
    curl -fsSL --retry 3 --max-time 300 -A "$HP_UA" -o "$dir/tpafs.csv" "$HP_TPAFS_URL" \
        || { warn "could not fetch the TPAFS list; going on without it"; rm -f "$dir/tpafs.csv"; }
    curl -fsSL --retry 3 --max-time 300 -A "$HP_UA" -o "$dir/tracker.json" "$HP_TRACKER_URL" \
        || { warn "could not fetch the cms-hpt-tracker list; going on without it"; rm -f "$dir/tracker.json"; }
    # Every hospital website we have had a cms-hpt.txt from, and the hosts of the pages they say
    # link to their files. That is what keeps the crawl from depending on the two lists above.
    ch_query "
        SELECT DISTINCT domain FROM \`$DB\`.hospital_prices_domains WHERE entries > 0
        UNION DISTINCT
        SELECT DISTINCT domain(source_page_url) FROM \`$DB\`.hospital_prices_locations WHERE source_page_url != ''
        FORMAT TSVRaw" > "$dir/known.txt"
    hp_py hpt.py seeds "$dir/tpafs.csv" "$dir/tracker.json" "$dir/known.txt" > "$dir/seeds.txt"
    local n; n="$(wc -l < "$dir/seeds.txt")"
    # 3,896 from the two lists alone on 2026-11-27. Far fewer means the lists could not be read
    # and there is no earlier run to fall back on: a crawl of that would look complete and not be.
    [ "$n" -ge 2000 ] || die "only $n websites to ask; the seed lists did not load"
    log "seeds: $n websites"
}

# hp_crawl_one <domain> <dir> -> one status line: domain, http code, final url, error
hp_crawl_one() {
    local d="$1" dir="$2" out
    out="$(curl -sS -L --max-redirs 5 --connect-timeout 20 --max-time 60 --max-filesize 16777216 --cacert "$HP_CACERT" \
               -A "$HP_UA" -o "$dir/txt/$d" -w '%{http_code}\t%{url_effective}' \
               "https://$d/cms-hpt.txt" 2>"$dir/err/$d")"
    local rc=$?
    local err=""
    [ $rc = 0 ] || err="$(tr '\n\t' '  ' < "$dir/err/$d" | sed 's/^curl: //' | cut -c1-300)"
    [ -n "$out" ] || out=$'000\t'
    printf '%s\t%s\t%s\n' "$d" "$out" "$err"
    rm -f "$dir/err/$d"
}

# hp_crawl - step 2. Skipped when this run date's crawl is already recorded.
hp_crawl() {
    local dir; dir="$(hp_run_dir)/crawl"
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_domains WHERE run_date = '$HP_RUN_DATE'")" != 0 ]; then
        log "the crawl of $HP_RUN_DATE is already recorded; reusing it"
        return 0
    fi
    rm -rf "$dir"; mkdir -p "$dir/txt" "$dir/err"
    hp_seeds "$dir"
    log "crawl: asking $(wc -l < "$dir/seeds.txt") websites for /cms-hpt.txt, $HP_CRAWL_JOBS at once"
    export -f hp_crawl_one; export HP_UA; HP_CACERT="$(hp_ca_bundle)"; export HP_CACERT
    xargs -d '\n' -P "$HP_CRAWL_JOBS" -I{} bash -c 'hp_crawl_one "$1" "$2"' _ {} "$dir" \
        < "$dir/seeds.txt" > "$dir/status.tsv"
    hp_py hpt.py parse "$HP_RUN_DATE" "$dir/txt" "$dir/status.tsv" \
        "$dir/domains.tsv" "$dir/locations.tsv" "$dir/urls.txt"
    local ok entries urls
    ok="$(awk -F'\t' '$6 > 0' "$dir/domains.tsv" | wc -l)"
    entries="$(wc -l < "$dir/locations.tsv")"
    urls="$(wc -l < "$dir/urls.txt")"
    log "crawl: $ok websites served a cms-hpt.txt, $entries locations, $urls distinct files"
    # 4,540 websites and 5,017 files on 2026-11-27 from this machine. A crawl that found a small
    # fraction of that is a network or a block on our side, and loading it would record a run in
    # which most hospitals had "disappeared".
    [ "$ok" -ge 2000 ] || die "only $ok websites served a cms-hpt.txt; not recording this crawl"
    # Locations first: a crawl whose domains are recorded is taken as complete by the next run.
    ch --query "INSERT INTO \`$DB\`.hospital_prices_locations FORMAT TabSeparated" < "$dir/locations.tsv" \
        || die "could not record the locations"
    ch --query "INSERT INTO \`$DB\`.hospital_prices_domains FORMAT TabSeparated" < "$dir/domains.tsv" \
        || die "could not record the crawl"
}

# hp_urls -> the run's distinct mrf-urls, from the table (so a resumed run needs no crawl files)
#
# Spaces are encoded rather than refused: hospitals write links like
# ".../Alice Peck Day Memorial_standardcharges.csv" into their cms-hpt.txt, and 20 of the
# 2026-11-27 crawl's files were skipped for it until this did. The fetch row carries the encoded
# form; HP_URL_SQL is the one expression for it, shared with the monitor.
HP_URL_SQL="replaceAll(trimBoth(mrf_url), ' ', '%20')"
hp_urls() {
    ch_query "
        SELECT DISTINCT $HP_URL_SQL AS u FROM \`$DB\`.hospital_prices_locations
        WHERE run_date = '$HP_RUN_DATE' AND match(u, '^https?://[^\\\\s]+\$')
        ORDER BY 1 FORMAT TSVRaw"
}

# hp_record_fetch <url> <status> <error> <bytes> <sha256> <etag> <last-modified epoch|''> <new 0|1> <seconds>
hp_record_fetch() {
    local lm="NULL"
    [ -z "$7" ] || lm="toDateTime($7)"
    ch_query "INSERT INTO \`$DB\`.hospital_prices_fetches
              SELECT toDate('$HP_RUN_DATE'), now(), {url:String}, $2, {err:String}, $4, '$5', {etag:String}, $lm, $8, $9" \
        --param_url="$1" --param_err="$3" --param_etag="$6" >/dev/null
}


# hp_load_member <file> <member> <sha256> <url> <fetched_at> <last-modified> <bytes>
# Parses one file (or one member of a zip or workbook) into the charges table and records it.
#
# mrf.py exits 3 for a file it cannot finish - a JSON document cut off half way, a zip that will
# not open. That is the source's doing, and the file is recorded with format 'error' and no rows
# (whatever it had streamed is dropped), rather than retried on every run. Any other failure, of
# the parser or of the insert, is ours: nothing is recorded and the URL is tried again next run.
hp_load_member() {
    local f="$1" member="$2" sha="$3" url="$4" fetched="$5" lm="$6" bytes="$7"
    local fid qid meta rows written pv st
    fid="$(hp_py mrf.py file-id "$sha" "$member")"
    pv="$(sed -n 's/^PARSER_VERSION = \([0-9]*\)$/\1/p' "$DATASET_DIR/mrf.py")"
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_files FINAL WHERE file_id = $fid AND parser_version >= $pv")" != 0 ]; then
        return 0
    fi
    qid="hospital_prices-$fid-v$pv"
    meta="$f.$fid.meta.json"
    drop_parts_of hospital_prices_charges "$qid"
    set +e
    hp_py mrf.py parse "$f" "$member" "$fid" "$meta" 2>"$meta.err" \
        | ch --query_id "$qid" --max_insert_threads 1 --max_insert_block_size 1048576 \
             --min_insert_block_size_rows 1048576 --min_insert_block_size_bytes 268435456 \
             --query "INSERT INTO \`$DB\`.hospital_prices_charges ($HP_CHARGE_COLUMNS) FORMAT TabSeparated"
    st=("${PIPESTATUS[@]}")
    set -e
    # A file with no rows (unsupported, or empty of charges) sends the insert nothing, and an
    # INSERT with no data is an error (Code 108) - so the insert's status only counts when the
    # parser produced rows.
    rows="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["rows"])' "$meta" 2>/dev/null || echo "")"
    if [ "${st[0]}" = 3 ]; then
        drop_parts_of hospital_prices_charges "$qid"
    elif [ "${st[0]}" != 0 ] || [ -z "$rows" ] || { [ "$rows" != 0 ] && [ "${st[1]}" != 0 ]; }; then
        warn "$url${member:+ ($member)}: the parse (exit ${st[0]}) or the insert (exit ${st[1]}) failed; undoing it: $(tail -c 600 "$meta.err" | tr '\n' ' ')"
        drop_parts_of hospital_prices_charges "$qid"
        rm -f "$meta" "$meta.err"
        return 1
    elif [ "$rows" != 0 ]; then
        written="$(inserted_rows "$qid")"
        if [ "$written" != "$rows" ]; then
            warn "$url${member:+ ($member)}: parsed $rows rows but the insert wrote $written; undoing it"
            drop_parts_of hospital_prices_charges "$qid"
            rm -f "$meta" "$meta.err"
            return 1
        fi
    fi
    hp_py hpt.py ledger "$meta" "$fid" "$sha" "$member" "$url" "$fetched" "$lm" "$bytes" \
        | ch --query "INSERT INTO \`$DB\`.hospital_prices_files FORMAT JSONEachRow" \
        || { warn "$url: could not write the ledger row"; rm -f "$meta" "$meta.err"; return 1; }
    log "$url${member:+ ($member)}: $(python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["format"], m["version"] or "-", m["rows"], "rows,", m["payer_plans"], "payer-plans", ("- " + m["error"][:200]) if m["error"] else "")' "$meta")"
    rm -f "$meta" "$meta.err"
}

# hp_last_fetch <url> -> "<sha256>|<etag>|<last-modified as an HTTP date>" of the newest fetch that
# had content; '|' rather than a tab, because read collapses consecutive tabs and an empty ETag
# would move the date into its place.
hp_last_fetch() {
    ch_query "
        SELECT concat(sha256, '|', replaceAll(etag, '|', ''), '|',
                      if(isNull(http_last_modified), '', formatDateTime(http_last_modified, '%a, %d %b %Y %H:%i:%s GMT', 'UTC')))
        FROM \`$DB\`.hospital_prices_fetches
        WHERE url = {u:String} AND sha256 != '' ORDER BY fetched_at DESC LIMIT 1 FORMAT TSVRaw" --param_u="$1"
}

# hp_header <file> <name> -> the value of a header in the last response of a curl -D dump
hp_header() {
    awk -v n="$2" 'BEGIN { IGNORECASE = 1 } /^HTTP\// { v = "" }
        tolower(substr($0, 1, length(n) + 1)) == tolower(n) ":" { v = substr($0, length(n) + 2); sub(/^[ \t]+/, "", v) }
        END { print v }' "$1" 2>/dev/null | tr -d '\r'
}

# hp_load_url <url> - one unit: fetch, and load if new
hp_load_url() {
    local url="$1" dir="$WORK_DIR/dl" key f hdr out code size secs etag lmh lm="" sha
    local prev_sha="" prev_etag="" prev_lm="" fetched new=0 err="" failed=0 m members before
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_fetches WHERE run_date = '$HP_RUN_DATE' AND url = {u:String}" --param_u="$url")" != 0 ]; then
        return 0
    fi
    mkdir -p "$dir"
    key="$(printf '%s' "$url" | sha256sum | cut -c1-24)"
    f="$dir/$key.bin"; hdr="$dir/$key.hdr"
    IFS='|' read -r prev_sha prev_etag prev_lm < <(hp_last_fetch "$url") || true
    local cond=()
    # Only when the content behind the old validators is actually loaded: a 304 for a file whose
    # load failed would keep it missing for ever.
    if [ -n "$prev_sha" ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_files WHERE sha256 = '$prev_sha'")" != 0 ]; then
        [ -z "$prev_etag" ] || cond+=(-H "If-None-Match: $prev_etag")
        [ -z "$prev_lm" ] || cond+=(-H "If-Modified-Since: $prev_lm")
    fi
    fetched="$(date -u '+%F %T')"
    out="$(curl -sS -L --max-redirs 10 --connect-timeout 30 --max-time "$HP_FILE_TIMEOUT" \
               --speed-limit 2000 --speed-time 600 --cacert "$(hp_ca_bundle)" -A "$HP_UA" ${cond[@]+"${cond[@]}"} \
               -D "$hdr" -o "$f" -w '%{http_code}\t%{size_download}\t%{time_total}' "$url" 2>"$f.err")" \
        || err="$(tr '\n\t' '  ' < "$f.err" | sed 's/^curl: //' | cut -c1-300)"
    IFS=$'\t' read -r code size secs <<<"${out:-000	0	0}"
    code="$((10#${code:-0}))"
    # Some cms-hpt.txt files list http:// links to vendors that only listen on 443 (Elevate's
    # and Craneware's file services, 2026-11): no answer at all on port 80, a 200 in under a
    # second over https. The URL as listed stays the identity of the fetch.
    if [ "$code" = 0 ] && [[ "$url" == http://* ]]; then
        err=""
        out="$(curl -sS -L --max-redirs 10 --connect-timeout 30 --max-time "$HP_FILE_TIMEOUT" \
                   --speed-limit 2000 --speed-time 600 --cacert "$(hp_ca_bundle)" -A "$HP_UA" ${cond[@]+"${cond[@]}"} \
                   -D "$hdr" -o "$f" -w '%{http_code}\t%{size_download}\t%{time_total}' "https://${url#http://}" 2>"$f.err")" \
            || err="$(tr '\n\t' '  ' < "$f.err" | sed 's/^curl: //' | cut -c1-300)"
        IFS=$'\t' read -r code size secs <<<"${out:-000	0	0}"
        code="$((10#${code:-0}))"
    fi
    etag="$(hp_header "$hdr" etag)"
    lmh="$(hp_header "$hdr" last-modified)"
    [ -z "$lmh" ] || lm="$(date -u -d "$lmh" +%s 2>/dev/null || true)"
    rm -f "$hdr" "$f.err"
    if [ "$code" = 304 ]; then
        hp_record_fetch "$url" 304 "" 0 "$prev_sha" "${etag:-$prev_etag}" "$lm" 0 "${secs:-0}"
        rm -f "$f"; return 0
    fi
    if [ "$code" != 200 ] || [ -n "$err" ] || [ ! -s "$f" ]; then
        [ -n "$err" ] || [ "$code" != 200 ] || err="empty response"
        hp_record_fetch "$url" "$code" "$err" "${size:-0}" "" "$etag" "$lm" 0 "${secs:-0}"
        rm -f "$f"; return 0
    fi
    sha="$(sha256sum "$f" | cut -c1-64)"
    size="$(stat -c %s "$f")"
    # The same content at two URLs, fetched by two workers at the same moment, must be loaded
    # once: whoever makes the directory loads it, and the other waits and then finds it loaded.
    # hp_run clears the locks before it starts workers, so one left by a killed run cannot hang.
    until mkdir "$dir/$sha.lock" 2>/dev/null; do sleep 10; done
    # A plain file is one member, ''; a zip of nothing loadable is none, and is then recorded as
    # that one unsupported member too.
    members="$(hp_py mrf.py members "$f" 2>/dev/null)" || members=""
    while IFS= read -r m; do
        before="$(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_files FINAL WHERE sha256 = '$sha'")"
        hp_load_member "$f" "$m" "$sha" "$url" "$fetched" "$lm" "$size" || failed=1
        [ "$(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_files FINAL WHERE sha256 = '$sha'")" = "$before" ] || new=1
    done <<<"$members"
    if [ "$new" = 1 ] && [ "$HP_MIRROR" = 1 ] && r2_configured; then
        r2_exists "raw/$DATASET/$sha.zst" \
            || { zstd -q -T4 -10 -c "$f" > "$f.zst" && r2_upload "$f.zst" "raw/$DATASET/$sha.zst"; } \
            || warn "$url: could not mirror the file to raw/$DATASET/"
        rm -f "$f.zst"
    fi
    rmdir "$dir/$sha.lock"
    rm -f "$f"
    # No fetch row for a file that failed to load: the URL stays pending for a rerun.
    [ "$failed" = 0 ] || return 1
    hp_record_fetch "$url" 200 "" "$size" "$sha" "$etag" "$lm" "$new" "${secs:-0}"
}

# hp_load_host <host> - every pending URL of one host, one after another
hp_load_host() {
    local host="$1" url rc=0
    while IFS= read -r url; do
        hp_load_url "$url" || rc=1
    done < <(awk -F'\t' -v h="$host" '$1 == h {print $2}' "$(hp_run_dir)/work.tsv")
    return $rc
}

# hp_run <worker script> - the whole run
hp_run() {
    local script="$1" n hosts failed
    mkdir -p "$(hp_run_dir)"
    # No worker is running yet (the dataset lock is ours), so anything in the download directory
    # is left over from a killed run: half-downloaded files, and per-content locks that would
    # otherwise make a worker wait for ever.
    rm -rf "$WORK_DIR/dl"
    hp_crawl
    hp_urls > "$(hp_run_dir)/urls.txt"
    if [ -n "${HP_LIMIT:-}" ]; then             # smoke tests only: the first N files
        head -n "$HP_LIMIT" "$(hp_run_dir)/urls.txt" > "$(hp_run_dir)/urls.limit"
        mv "$(hp_run_dir)/urls.limit" "$(hp_run_dir)/urls.txt"
    fi
    n="$(wc -l < "$(hp_run_dir)/urls.txt")"
    [ "$n" -gt 0 ] || die "the crawl of $HP_RUN_DATE lists no files"
    awk '{ h = $0; sub(/^[a-zA-Z]+:\/\//, "", h); sub(/[\/?#].*$/, "", h); print tolower(h) "\t" $0 }' \
        "$(hp_run_dir)/urls.txt" > "$(hp_run_dir)/work.tsv"
    # The busiest hosts first, so the long queues are not what is left at the end.
    cut -f1 "$(hp_run_dir)/work.tsv" | sort | uniq -c | sort -rn | awk '{print $2}' > "$(hp_run_dir)/hosts.txt"
    hosts="$(wc -l < "$(hp_run_dir)/hosts.txt")"
    log "load: $n files on $hosts hosts, $HP_JOBS hosts at once"
    : > "$(hp_run_dir)/failed.txt"
    DATASETS_NO_LOCK=1 HP_RUN_DATE="$HP_RUN_DATE" xargs -d '\n' -P "$HP_JOBS" -I{} sh -c \
        '"$1" --host "$2" || echo "$2" >> "$3"' _ "$script" {} "$(hp_run_dir)/failed.txt" \
        < "$(hp_run_dir)/hosts.txt" || true
    failed="$(wc -l < "$(hp_run_dir)/failed.txt")"
    log "done: $(ch_query "SELECT count() FROM \`$DB\`.hospital_prices_fetches WHERE run_date = '$HP_RUN_DATE'") of $n files fetched, $(ch_query "SELECT countIf(new_content) FROM \`$DB\`.hospital_prices_fetches WHERE run_date = '$HP_RUN_DATE'") new; $failed host(s) with a file that failed to load (rerun to retry them)"
    [ "$failed" = 0 ] || return 1
}
