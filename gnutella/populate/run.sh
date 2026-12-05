#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# The Leipzig Gnutella traces (Klemm, Lindemann, Vernon, Waldhorst, IMC 2004; T12'04 of the TU Delft
# P2P Trace Archive): one daily gzipped log per day from 17 March to 23 April 2004, plus the country
# of every pseudonymised address. The University of Leipzig no longer serves them; the only copy is
# the Internet Archive's crawl of 12 June 2007, which stored the first 100 MiB of each file and no
# more, so 36 of the 37 days are cut short (and 20 April was never captured at all). Each archived
# file is checked against the exact byte size the archive holds, its complete lines are parsed
# (populate/parse.sql) into gnutella_events, and the lines without the shape of any event go verbatim to
# gnutella_malformed_lines: per day, the two together must be every complete line.
# Idempotent: a table whose row count already matches is skipped.
#   GNU_FORCE=1  reload every table even if its count matches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables

GNU_ORIGIN="http://rvs.informatik.uni-leipzig.de/de/software/gnutella"
GNU_WAYBACK="https://web.archive.org/web"

# <file> <capture> <bytes as archived> <bytes as published, from the capture's Content-Length>
GNU_FILES=(
    "country.csv.gz 20070612152507 22702305 22702305"
    "gnutella-20040317-110557.tr.gz 20070612192643 104857322 309562338"
    "gnutella-20040318-110557.tr.gz 20070612163238 104857323 260090271"
    "gnutella-20040319-110557.tr.gz 20070612193333 104857323 190863072"
    "gnutella-20040320-110557.tr.gz 20070612190559 104857323 206200471"
    "gnutella-20040321-110557.tr.gz 20070612165817 104857323 241840006"
    "gnutella-20040322-110557.tr.gz 20070612185306 104857322 271522185"
    "gnutella-20040323-110557.tr.gz 20070612183313 104857322 281898740"
    "gnutella-20040324-110557.tr.gz 20070612195716 104857323 240902969"
    "gnutella-20040325-110557.tr.gz 20070612175655 104857323 232791312"
    "gnutella-20040326-110557.tr.gz 20070612173709 104857323 225713199"
    "gnutella-20040327-110557.tr.gz 20070612172411 104857323 191932517"
    "gnutella-20040328-120557.tr.gz 20070612162002 104857323 232347901"
    "gnutella-20040329-120557.tr.gz 20070612170509 104857323 253575054"
    "gnutella-20040330-120557.tr.gz 20070612184645 104857323 268252693"
    "gnutella-20040331-120557.tr.gz 20070612154111 104857322 281285023"
    "gnutella-20040401-120557.tr.gz 20070612182650 104857322 280254851"
    "gnutella-20040402-120557.tr.gz 20070612161332 104857323 203724326"
    "gnutella-20040403-120557.tr.gz 20070612163923 104857323 211566069"
    "gnutella-20040404-120557.tr.gz 20070612174345 104857323 239188696"
    "gnutella-20040405-120557.tr.gz 20070612171100 104857322 269318200"
    "gnutella-20040406-120557.tr.gz 20070612180346 104857322 280132101"
    "gnutella-20040407-120557.tr.gz 20070612175037 104857323 244120183"
    "gnutella-20040408-120557.tr.gz 20070612191938 104857322 440766976"
    "gnutella-20040409-120557.tr.gz 20070612165143 104857322 457665198"
    "gnutella-20040410-120557.tr.gz 20070612173034 104857322 354573709"
    "gnutella-20040411-120557.tr.gz 20070612181033 104857322 419156681"
    "gnutella-20040412-120557.tr.gz 20070612155343 104857322 401828821"
    "gnutella-20040413-120557.tr.gz 20070612184009 104857323 217424049"
    "gnutella-20040414-120557.tr.gz 20070612185931 104857322 271133927"
    "gnutella-20040415-120557.tr.gz 20070612181723 104857323 263477070"
    "gnutella-20040416-120557.tr.gz 20070612171743 104857323 197372791"
    "gnutella-20040417-120557.tr.gz 20070612154738 104857323 178550031"
    "gnutella-20040418-120557.tr.gz 20070612160026 104857323 216543305"
    "gnutella-20040419-120557.tr.gz 20070612164534 104857323 251938900"
    "gnutella-20040421-120557.tr.gz 20070612162619 104857322 303839419"
    "gnutella-20040422-120557.tr.gz 20070612191233 104857323 229334879"
    "gnutella-20040423-120557.tr.gz 20070612182345 44963753 44963753"
)
# The project page as archived on the same day, and the trace documentation (its 2008 capture is
# the one with the full field list). Kept beside the data; nothing is loaded from them.
GNU_PAGES=(
    "index.php 20070612154058"
    "readme.txt 20080821190242"
)

# Totals over all days, for the idempotency check (the per-day checks below are what make them exact).
GNU_EVENTS=81602977
GNU_MALFORMED=903
GNU_COUNTRIES=3840053

gnu_fetch() {   # <file> <capture> <expected bytes or empty>
    local f="$1" ts="$2" want="$3" i rc n
    if [ -f "$WORK_DIR/$f" ] && { [ -z "$want" ] || [ "$(stat -c %s "$WORK_DIR/$f")" = "$want" ]; }; then
        return 0
    fi
    for i in $(seq 1 10); do
        rm -f "$WORK_DIR/$f.part"
        rc=0
        curl -fsSL --http1.1 -m 3600 -o "$WORK_DIR/$f.part" "$GNU_WAYBACK/${ts}id_/$GNU_ORIGIN/$f" || rc=$?
        n="$(stat -c %s "$WORK_DIR/$f.part" 2>/dev/null || echo 0)"
        # The archive declares the published length but sends only what it stored, so a cut capture
        # ends in curl error 18 (partial file): expected, as long as the size is exactly the stored one.
        if { [ $rc = 0 ] || [ $rc = 18 ]; } && { [ -z "$want" ] || [ "$n" = "$want" ]; } && [ "$n" -gt 0 ]; then
            mv "$WORK_DIR/$f.part" "$WORK_DIR/$f"
            return 0
        fi
        warn "$f: attempt $i got $n bytes (curl $rc), expected ${want:-any}"
        sleep 30
    done
    die "could not fetch $f from the Wayback Machine"
}

gnu_download() {
    local spec f ts archived
    for spec in "${GNU_PAGES[@]}"; do
        read -r f ts <<<"$spec"
        gnu_fetch "$f" "$ts" ""
    done
    for spec in "${GNU_FILES[@]}"; do
        read -r f ts archived _ <<<"$spec"
        [ -f "$WORK_DIR/$f" ] || log "downloading $f (capture $ts)"
        gnu_fetch "$f" "$ts" "$archived"
    done
}

# The complete lines of a trace file: all of them for a whole file (which must then decompress
# cleanly), and for a cut one everything up to the last newline - the rest is half a line.
gnu_lines() {   # <file> <complete 0|1>
    if [ "$2" = 1 ]; then
        gzip -t "$WORK_DIR/$1" || die "$1 is the whole file but does not decompress"
        gzip -dc "$WORK_DIR/$1" | wc -l
    else
        { gzip -dc "$WORK_DIR/$1" 2>/dev/null || true; } | wc -l
    fi
}

gnu_events() {
    local spec f ts archived original complete day n parsed got_events got_malformed staged_e staged_m staged_t sum_e=0 sum_m=0
    if [ "${GNU_FORCE:-0}" != 1 ] && [ "$GNU_EVENTS" != 0 ] \
        && [ "$(table_rows gnutella_events)" = "$GNU_EVENTS" ] \
        && [ "$(table_rows gnutella_malformed_lines)" = "$GNU_MALFORMED" ] \
        && [ "$(table_rows gnutella_traces)" = 37 ]; then
        log "gnutella_events, gnutella_malformed_lines and gnutella_traces are complete"
        return 0
    fi
    staged_e="$(create_staging gnutella_events)"
    staged_m="$(create_staging gnutella_malformed_lines)"
    staged_t="$(create_staging gnutella_traces)"
    parsed="$WORK_DIR/parsed.native"
    for spec in "${GNU_FILES[@]}"; do
        read -r f ts archived original <<<"$spec"
        [[ "$f" == gnutella-* ]] || continue
        day="$(sed -E 's/^gnutella-([0-9]{4})([0-9]{2})([0-9]{2})-.*/\1-\2-\3/' <<<"$f")"
        complete=0; [ "$archived" = "$original" ] && complete=1
        n="$(gnu_lines "$f" "$complete")"
        log "$day: $n complete lines"
        # Short-circuit evaluation off: see parse.sql (it costs ~10 KB a row otherwise).
        { gzip -dc "$WORK_DIR/$f" 2>/dev/null || true; } | head -n "$n" \
            | ch_local --input-format LineAsString --short_circuit_function_evaluation disable \
                --query "$(sed "s/{trace}/$day/" "$DATASET_DIR/populate/parse.sql")" --output-format Native >"$parsed" \
            || die "parsing $f failed"
        [ "$(ch_local --query "SELECT count() FROM file('$parsed', Native)")" = "$n" ] \
            || die "$day: the parse did not return one row per line"
        ch_insert_local "$staged_e" "SELECT * EXCEPT (ok, line) FROM file('$parsed', Native) WHERE ok" \
            || die "the insert of $day into gnutella_events failed"
        # An insert of no rows is an error (NO_DATA_TO_INSERT), and the one whole day has no malformed lines.
        if [ "$(ch_local --query "SELECT count() FROM file('$parsed', Native) WHERE NOT ok")" != 0 ]; then
            ch_insert_local "$staged_m" "SELECT trace, line FROM file('$parsed', Native) WHERE NOT ok" \
                || die "the insert of $day into gnutella_malformed_lines failed"
        fi
        # Native inserts match columns by name, so every one is aliased.
        ch_insert_local "$staged_t" "SELECT toDate('$day') AS trace, '$f' AS file, '$ts' AS capture,
                $original AS original_bytes, $archived AS archived_bytes, $complete = 1 AS complete, $n AS lines,
                minIf(time, ok) AS first_event, maxIf(time, ok) AS last_event FROM file('$parsed', Native)" \
            || die "the insert of $day into gnutella_traces failed"
        got_events="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged_e\` WHERE trace = '$day'")"
        got_malformed="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged_m\` WHERE trace = '$day'")"
        [ $((got_events + got_malformed)) = "$n" ] \
            || die "$day: $got_events events + $got_malformed malformed lines != $n lines"
        log "$day: $got_events events, $got_malformed malformed lines"
        sum_e=$((sum_e + got_events)); sum_m=$((sum_m + got_malformed))
    done
    rm -f "$parsed"
    [ "$(table_rows "$staged_t")" = 37 ] || die "the staging table of gnutella_traces does not hold 37 days"
    if [ "$GNU_EVENTS" != 0 ]; then
        [ "$sum_e" = "$GNU_EVENTS" ] && [ "$sum_m" = "$GNU_MALFORMED" ] \
            || die "$sum_e events and $sum_m malformed lines, expected $GNU_EVENTS and $GNU_MALFORMED"
    fi
    replace_from_staging gnutella_events "$staged_e" move
    replace_from_staging gnutella_malformed_lines "$staged_m" move
    replace_from_staging gnutella_traces "$staged_t" move
    log "gnutella_events: $(table_rows gnutella_events) rows, gnutella_malformed_lines: $(table_rows gnutella_malformed_lines)"
}

gnu_countries() {
    local staged
    if [ "${GNU_FORCE:-0}" != 1 ] && [ "$(table_rows gnutella_ip_countries)" = "$GNU_COUNTRIES" ]; then
        log "gnutella_ip_countries already holds all $GNU_COUNTRIES rows"
        return 0
    fi
    staged="$(create_staging gnutella_ip_countries)"
    # IP; CC with the code possibly empty. throwIf rejects any other shape rather than skipping it, and
    # toIPv4 throws on anything that is not an address.
    ch_insert_local "$staged" "
        SELECT toIPv4(g[1]) AS ip, g[2] AS country
        FROM (SELECT extractGroups(line, '^([0-9.]+); ([A-Z0-9]{2})?\$') AS g, line
              FROM file('$WORK_DIR/country.csv.gz', LineAsString, 'line String'))
        WHERE throwIf(length(g) != 2, 'a line of country.csv.gz has an unexpected shape') = 0" \
        || die "the insert into gnutella_ip_countries failed"
    [ "$(table_rows "$staged")" = "$GNU_COUNTRIES" ] \
        || die "the staging table of gnutella_ip_countries does not hold $GNU_COUNTRIES rows"
    replace_from_staging gnutella_ip_countries "$staged" move
    log "gnutella_ip_countries: $(table_rows gnutella_ip_countries) rows"
}

gnu_download
gnu_countries
gnu_events
