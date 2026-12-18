# The crawl itself runs on the ClickHouse Cloud service in MARKETING_CH_* (config.env): a crawler
# inserts the curl transcript and the HTML of each front page into default.minicrawl, and the
# materialized view views.minicrawl_processor parses them into default.minicrawl_processed. That
# parsed table is what this dataset copies, under the name minicrawl; see populate/run.sh.
#
# This dataset used to crawl from the writer itself, into a raw table that update/process.sql then
# parsed (the same transformation as the view's). Both went when the raw table did - git history
# has them.

source "$REPO_ROOT/lib/cloud-import.sh"
CLOUD_PREFIX=MARKETING
CLOUD_SRC=minicrawl_processed

# Ours in our order. rank is a String at the source.
MC_COLUMNS="date, toUInt32(rank) AS rank, domain, is_idn, top_level_domain, success, log, title, text, converted_content,
    curl_error, curl_error_code, num_redirects, final_url, final_url_domain, redirect_urls, resolved_address,
    resolved_address_ipv4, resolved_address_ipv6, final_resolved_address, final_resolved_address_ipv4,
    final_resolved_address_ipv6, is_https, http_version, http_code, http_message, all_header_names, headers,
    last_headers, server_full, server, server_time, last_modified, expires, connection, content_type_all,
    content_type, content_type_charset, real_content_length, header_content_length, transfer_encoding,
    powered_by_full, powered_by, redirect_by, age, has_etag, has_csp, has_hsts, hsts_max_age,
    hsts_include_subdomains, csp_report, keep_alive_timeout, keep_alive_max, via, header_content_language,
    header_content_country, accept_client_hints, accept_ranges, upgrade_protocols, tls_version, tls_cipher,
    alpn_protocol, certificate_ok, certificate_cn, certificate_issuer, certificate_issuer_country,
    certificate_start_date, certificate_expire_date, doctype_tag, doctype, doctype_id, doctype_url, is_utf8,
    unique_tags, tags_attributes, links, images, scripts, iframes, stylesheets, external_links, external_images,
    external_scripts, external_iframes, external_stylesheets, external_links_domains, external_images_domains,
    external_scripts_domains, external_iframes_domains, external_stylesheets_domains, script_languages, icon,
    xml_namespaces, bom, html_language_full, html_language, html_language_country, meta, generator, nel_url,
    nel_group"

# What the check hashes, the same expressions on both sides: every scalar column as it is, and the
# length of every String that can be large and of every array and map. Hashing the HTML, the log
# and the tag attributes themselves would read the bulk of 18 TiB a second time on each side,
# and what a copy can lose is rows, not bytes inside a value that arrived.
MC_CHECKED="date, toUInt32(rank), domain, is_idn, top_level_domain, success, length(log), title, length(text),
    length(converted_content), curl_error, curl_error_code, num_redirects, final_url, final_url_domain,
    length(redirect_urls), resolved_address, resolved_address_ipv4, resolved_address_ipv6, final_resolved_address,
    final_resolved_address_ipv4, final_resolved_address_ipv6, is_https, http_version, http_code, http_message,
    length(all_header_names), length(headers), length(last_headers), server_full, server, server_time,
    last_modified, expires, connection, content_type_all, content_type, content_type_charset, real_content_length,
    header_content_length, transfer_encoding, powered_by_full, powered_by, redirect_by, age, has_etag, has_csp,
    has_hsts, hsts_max_age, hsts_include_subdomains, csp_report, keep_alive_timeout, keep_alive_max, via,
    header_content_language, header_content_country, accept_client_hints, accept_ranges, length(upgrade_protocols),
    tls_version, tls_cipher, alpn_protocol, certificate_ok, certificate_cn, certificate_issuer,
    certificate_issuer_country, certificate_start_date, certificate_expire_date, doctype_tag, doctype, doctype_id,
    doctype_url, is_utf8, length(unique_tags), length(tags_attributes), length(links), length(images),
    length(scripts), length(iframes), length(stylesheets), length(external_links), length(external_images),
    length(external_scripts), length(external_iframes), length(external_stylesheets),
    length(external_links_domains), length(external_images_domains), length(external_scripts_domains),
    length(external_iframes_domains), length(external_stylesheets_domains), length(script_languages), icon,
    length(xml_namespaces), bom, html_language_full, html_language, html_language_country, length(meta), generator,
    nel_url, nel_group"

# The source holds more than one row for some (domain, date) pairs, and they are of two kinds. In
# June 2024 and September 2025 the crawler ran twice on some days, hours apart - two real crawls,
# different server_time and sometimes different pages: 342 such pairs in one 1/512 slice. Since
# the 2026-11-20 restart the duplicates are byte-identical re-inserts. The table holds one row per
# site per day, so one is kept: THE LATER CRAWL OF THE DAY, as the ReplacingMergeTree would keep
# the later insert.
#
# The choice has to be deterministic, and that is the whole point. `LIMIT 1 BY` alone keeps an
# arbitrary row, so the source check and the copy picked different crawls and slice 3 came back
# with the right count and the wrong hash. So the row kept is the one with the largest
# (server_time, hash of the checked columns) in its pair - the hash breaks ties when server_time is
# zero or equal - and LIMIT 1 BY then only chooses among rows identical in every checked column,
# which the check cannot tell apart. Reading the cheap columns twice at the source is the cost.
#
# mc_pick <condition> -> a WHERE clause selecting the kept row of every pair matching it
mc_pick() {
    printf '%s' "$1 AND (domain, date, (server_time, cityHash64($MC_CHECKED))) IN (
        SELECT domain, date, max((server_time, cityHash64($MC_CHECKED)))
        FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\` WHERE $1 GROUP BY domain, date)"
}
MC_DEDUP="LIMIT 1 BY domain, date"

# minicrawl_cutoff: the last day populate copies, pinned on first use - see populate/run.sh.
minicrawl_cutoff() {
    local c; c="$(state_get cutoff)"
    if [ -z "$c" ]; then
        c="$(date -u -d '2 days ago' +%F)"
        state_set cutoff "$c"
    fi
    printf '%s' "$c"
}

# cloud_check <condition> -> "count<TAB>hash" of the source rows matching it, deduplicated
cloud_check() {
    cloud_client --query "SELECT count(), sum(cityHash64(*)) FROM (
        SELECT $MC_CHECKED FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\` WHERE $(mc_pick "$1") $MC_DEDUP) FORMAT TSV"
}

# local_check <qualified table> <condition> -> the same over a table here (ours or a stage); not
# deduplicated, so a row copied twice shows up rather than being hidden.
#
# Prints nothing if the check itself fails, after three tries a minute apart. The check reads the
# whole range and can be stopped by the writer's memory limit like anything else; on 2026-12-05
# that empty answer read as a mismatch and set off a DELETE and re-insert of 4.36 M rows (slice
# 66). Callers must take an empty answer as "unknown", never as "different".
#
# text and converted_content are measured by their .size subcolumns, not length(). The two carry
# text indexes, and for those columns (only) the writer does not rewrite length() to the
# subcolumn: it read every page, 110 GiB for a range of 1.15 M rows against 24 MiB by .size, and
# a slice took 4.5 minutes to check. The values and the hash are the same (checked 2026-12-18).
local_check() {
    local n out cols="${MC_CHECKED//length(text)/text.size}"
    cols="${cols//length(converted_content)/converted_content.size}"
    for n in 1 2 3; do
        out="$(ch_query "SELECT count(), sum(cityHash64(*)) FROM (SELECT $cols FROM $1 WHERE $2) FORMAT TSV" </dev/null)" || out=""
        [ -n "$out" ] && { printf '%s\n' "$out"; return 0; }
        [ "$n" = 3 ] || sleep 60
    done
    return 0
}

# cloud_copy_into <qualified table> <condition>
# A row is about 225 KB uncompressed on average and pages run to 357 MiB, so blocks are sized by
# bytes: a million-row default would be a quarter of a terabyte.
#
# Writer memory is mostly the text index of each block being built, times the insert threads.
# The writer runs 16 insert threads, each squashing its own block up to the byte threshold before
# it writes a part, so with 2 GiB blocks one insert held 61 GiB after 18 GiB of input without
# having written a part; two threads of 1 GiB still peaked at 32 GiB. The copy is bound by the
# one stream out of Cloud (~50-150 MB/s), so one thread of 512 MiB loses nothing, and several
# slices can run side by side.
#
# The read is unordered. Reading in sort order looked attractive and is not affordable at the
# source, a shared production service of 108 GiB: it keeps a stream open on every part that
# overlaps the range (~210) and peaked at 10.8-14.7 GB for one query, and with 1024-row blocks its
# merge once asked for a 32 GiB chunk (pages run to 357 MiB, and a site that serves one daily
# puts hundreds side by side) and was killed at the service limit. Unordered it takes 1-2 GB. Order
# does not matter for size either: the source's 6-day parts, every domain mixed, hold
# converted_content at 11.8:1. (A test range that came out at 2.9:1 was one domain serving a 357
# MiB application/octet-stream blob as its front page, 25 of the range's 32.6 GiB.) The per-query
# memory cap makes a runaway our failure - the next run redoes the slice - never the service's.
#
# Blocks start at 64 rows (~14 MB of a typical page) and shrink eightfold on every new attempt at
# the same range: 64, 8, 1. No one size fits. 1024 tripped the cap on slice 27 (reading `text`
# asked for a 4 GiB chunk), and 64 still tripped it on slice 120, where pages run to hundreds of
# MB and 64 of them made reading converted_content ask for 2 GiB. One row is at most 357 MiB, so
# the last step always fits, and ordinary ranges never leave the fast path. The attempts are
# counted per condition in the state dir, so a re-run picks up where the last one failed.
cloud_copy_into() {
    local key n rows
    key="$(printf '%s' "$2" | cksum | cut -d' ' -f1)"
    mkdir -p "$STATE_DIR/copy-attempts"
    n="$(cat "$STATE_DIR/copy-attempts/$key" 2>/dev/null || echo 0)"
    echo $(( n + 1 )) > "$STATE_DIR/copy-attempts/$key"
    rows=$(( ${MINICRAWL_BLOCK_ROWS:-64} >> (3 * n) )); [ "$rows" -ge 1 ] || rows=1
    [ "$n" = 0 ] || log "attempt $(( n + 1 )) at this range: $rows-row blocks"
    if [ "$n" -lt 3 ]; then
        mc_copy_pipe "$1" "$2" "$rows" "${MINICRAWL_CLOUD_MEMORY:-8000000000}"
        return
    fi
    # LARGE-VALUE MODE, once 1-row blocks have failed too. Ten domains serve pages of 0.76-2.4 GB
    # (alaxsa.in, ggc-project.de, mn1c.com, ...), and a range read packs several of them into one
    # column buffer whatever max_block_size and max_threads say: on 2026-12-04 a read of alaxsa.in
    # alone, one thread, 1-row blocks, asked for an 8 GiB chunk of converted_content and passed
    # 20 GB, while one (domain, date) of it read in 2 s and 6.1 GB. So every row holding a value of
    # MINICRAWL_HUGE_BYTES or more is read by its key, one query each, and the rest of the range
    # in one read; all of it lands in the same table, and the caller checks the whole.
    local huge=() k d keys="" mem="${MINICRAWL_CLOUD_MEMORY_LARGE:-20000000000}" t="${MINICRAWL_HUGE_BYTES:-100000000}"
    mapfile -t huge < <(cloud_client --query "
        SELECT DISTINCT hex(domain), date FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\`
        WHERE $2 AND greatest(text.size, converted_content.size, log.size) >= $t ORDER BY 1, 2 FORMAT TSV") \
        || return 1
    log "large-value mode: ${#huge[@]} page(s) of $((t / 1000000)) MB or more read one at a time, the rest in one read"
    for k in "${huge[@]}"; do
        IFS=$'\t' read -r k d <<<"$k"
        keys+="${keys:+, }(unhex('$k'), toDate('$d'))"
    done
    local huge_mem="${MINICRAWL_CLOUD_MEMORY_HUGE:-48000000000}" rest="$2"
    [ -z "$keys" ] || rest="$2 AND (domain, date) NOT IN ($keys)"
    # The rest is not cheap either. A gigabyte page shares its granule with the small rows around
    # it, and a granule is read whole before anything is filtered: slice 27 without its 37 big
    # pages still passed 20 GB with the threads reading such granules side by side (one domain of
    # it alone took 10.8 GB). So it gets the treatment of the big pages below - one thread, their
    # cap, and their lock.
    ( flock 9
      mc_copy_pipe "$1" "$rest" 1 "$huge_mem" --max_threads 1 ) 9>"$STATE_DIR/huge-read.lock" || return 1
    [ -n "$keys" ] || return 0
    # By key is not narrow enough either: a day crawled twice has two such rows under one key, and
    # both are read in full before mc_pick drops one (alaxsa.in, 2024-10-26: 20 GB). So the kept
    # row is located first, as a part and an offset, and only that row is read. The source is
    # live; a merge renaming the part in between reads nothing, and the check then fails the try.
    #
    # Even one row costs its neighbours. The source's granules adapt to the average row of a
    # block, so a site's consecutive gigabyte days share one (alaxsa.in, 2024-10-24..27, 1.47-1.59
    # GB each), and reading any of them reads through the others: 21.5 GB for the one row of
    # 2024-10-26, measured. Hence the cap of its own and one thread.
    local loc p o
    for k in "${huge[@]}"; do
        IFS=$'\t' read -r k d <<<"$k"
        loc="$(cloud_client --max_memory_usage "$mem" --query "
            SELECT _part, _part_offset FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\`
            WHERE $(mc_pick "$2 AND domain = unhex('$k') AND date = '$d'") LIMIT 1 FORMAT TSV")" || return 1
        IFS=$'\t' read -r p o <<<"$loc"
        [ -n "$o" ] || { warn "no row to keep for $k on $d"; return 1; }
        # Under a lock, so the slices running side by side never put two of these on the service
        # at once.
        ( flock 9
          cloud_client --max_block_size 1 --max_threads 1 --max_memory_usage "$huge_mem" \
            --query "SELECT $MC_COLUMNS FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\`
                     PREWHERE domain = unhex('$k') AND date = '$d' AND _part = '$p' AND _part_offset = $o FORMAT Native" \
            | mc_insert_native "$1" ) 9>"$STATE_DIR/huge-read.lock" || return 1
    done
}

# mc_copy_pipe <qualified table> <condition> <block rows> <source memory cap> [client args]: one read, one insert.
# The condition is a PREWHERE as well: the mc_pick IN is not moved there by itself, and without
# it the big columns are read for every row of the range before anything is filtered - including
# the gigabyte pages the large-value mode has just excluded.
#
# The query goes through a file, not the command line: in large-value mode the condition lists
# every big page's key, and it appears several times over, so with 927 of them (slice 288,
# 2026-12-06) one argument passed the kernel's 128 KiB limit and the client never started
# ("Argument list too long").
mc_copy_pipe() {
    local target="$1" cond="$2" rows="$3" mem="$4" qf rc; shift 4
    qf="$(mktemp -p "${STATE_DIR:?}" mc-query.XXXXXX)" || return 1
    printf '%s\n' "SELECT $MC_COLUMNS FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\` PREWHERE $cond WHERE $(mc_pick "$cond") $MC_DEDUP FORMAT Native" > "$qf"
    cloud_client --max_block_size "$rows" --max_memory_usage "$mem" "$@" --queries-file "$qf" \
        | mc_insert_native "$target"
    rc=$?
    rm -f "$qf"
    return "$rc"
}
mc_insert_native() {
    ch --max_insert_threads "${MINICRAWL_INSERT_THREADS:-1}" \
       --min_insert_block_size_rows 0 --min_insert_block_size_bytes "${MINICRAWL_INSERT_BLOCK_BYTES:-536870912}" \
       --query "INSERT INTO $1 FORMAT Native"
}

# mc_load_range <tag> <condition> <want>: brings the source rows matching <condition> into our
# table, in two phases, and returns 0 once our table matches <want> (cloud_check of it) there.
#
# STAGED, BECAUSE THE WRITER IS SHARED. Copying straight from Cloud into the table, as this did up
# to 2026-12-03, failed 23 of 27 slices on a day the writer was also running the fineweb, cpp and
# ethereum_logs loads: at ~150 GiB of RSS the overcommit tracker stops the largest query, and an
# insert building a text index is the largest. Every failure left a partial range behind, and
# clearing those ranges with one lightweight DELETE took 19 hours (38 slices, 2026-12-02/03). So:
#
#   copy:    the range streams from Cloud into a stage table on the local disk - plain MergeTree,
#            no indexes, merges off - and is checked there against <want>. A Cloud memory cap
#            (cloud_copy_into shrinks its blocks per attempt) or a dropped connection costs a
#            re-copy onto local disk and nothing in our table.
#   top-up:  one INSERT ... SELECT from the stage of the pairs our table does not hold in the
#            range yet. A killed insert keeps the parts it committed, each of whole rows, and the
#            next attempt adds the rest - so it is simply retried, and the partial ranges earlier
#            runs left are completed rather than deleted.
#
# The top-up is only right if what is already there is right, which the final check establishes:
# on a mismatch (rows of an older pick, or doubled) the range is cleared and inserted again.
MC_STAGE_DB="${CLOUD_STAGE_DB:-cloud_stage}"
mc_load_range() {
    local tag="$1" cond="$2" want="$3" n got
    local s="\`$MC_STAGE_DB\`.\`minicrawl_$tag\`" t="\`$DB\`.minicrawl" ok="$STATE_DIR/staged.d/$tag"
    mkdir -p "$STATE_DIR/staged.d"
    ch_query "CREATE DATABASE IF NOT EXISTS \`$MC_STAGE_DB\`" || return 1
    if [ ! -e "$ok" ] || [ "$(ch_query "EXISTS TABLE $s")" != 1 ]; then
        rm -f "$ok"
        for n in 1 2 3; do
            [ "$n" = 1 ] || { warn "$tag: staging attempt $((n - 1)) failed; retrying in 60 s"; sleep 60; }
            ch_query "DROP TABLE IF EXISTS $s SYNC $DROP_LIMITS" || continue
            ch_query "CREATE TABLE $s ENGINE = MergeTree ORDER BY (domain, date)
                      SETTINGS disk = 'default', max_bytes_to_merge_at_max_space_in_pool = 1,
                               max_bytes_to_merge_at_min_space_in_pool = 1
                      EMPTY AS SELECT * FROM $t" || continue
            cloud_copy_into "$s" "$cond" </dev/null || continue
            got="$(local_check "$s" 1)"
            [ "$got" = "$want" ] && { printf '%s\n' "$got" > "$ok"; break; }
            warn "$tag: staged [$got], the source has [$want]"
        done
        [ -e "$ok" ] || { ch_query "DROP TABLE IF EXISTS $s SYNC $DROP_LIMITS"; return 1; }
    fi
    # One-row read blocks: rows average 225 KB but run past a gigabyte, and the slices that need the
    # large-value mode hold hundreds of pages over 100 MB. At 64 rows a block (until 2026-12-05) a
    # read block of those was many gigabytes, and growing the string buffer to hold it asked the
    # writer for 4.5, 9 and 18 GiB at a time: slices 66, 178, 233 and 283 failed all five attempts
    # on the shared memory limit. The insert still squashes the rows into 512 MB blocks.
    local insert="INSERT INTO $t SELECT * FROM $s
        WHERE (domain, date) NOT IN (SELECT domain, date FROM $t WHERE $cond)
        SETTINGS max_threads = 1, max_insert_threads = 1, max_block_size = 1,
                 min_insert_block_size_rows = 0, min_insert_block_size_bytes = ${MINICRAWL_INSERT_BLOCK_BYTES:-536870912}"
    for n in 1 2 3 4 5; do
        ch_query "$insert" </dev/null && break
        [ "$n" -lt 5 ] || { warn "$tag: the insert failed five times; the stage is kept for the next run"; return 1; }
        warn "$tag: the insert failed (attempt $n); the next one adds what is missing, in $((n * 120)) s"
        sleep $((n * 120))
    done
    got="$(local_check "$t" "$cond")"
    [ -n "$got" ] || { warn "$tag: the check after the top-up failed three times; the stage is kept for the next run"; return 1; }
    if [ "$got" != "$want" ]; then
        warn "$tag: our table holds [$got] after the top-up, the source [$want]; clearing the range and inserting it again"
        ch_query "DELETE FROM $t WHERE $cond" --max_execution_time 0 </dev/null || return 1
        ch_query "$insert" </dev/null || return 1
        got="$(local_check "$t" "$cond")"
        [ "$got" = "$want" ] || { warn "$tag: still [$got] against [$want]"; return 1; }
    fi
    ch_query "DROP TABLE IF EXISTS $s SYNC $DROP_LIMITS"
    rm -f "$ok"
}
