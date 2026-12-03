# abuse_ch - the abuse.ch projects that are free of restrictions: Feodo Tracker, the SSL Blacklist
# and YARAify's rules.
#
# Licence. abuse.ch's terms of use (https://abuse.ch/terms-of-use/, updated 2026-10-21), 3.4:
# "Feodo Tracker, SSL Blacklist and YARAify are all currently free to use without limitations ...
# according to Creative Commons principles (CC0) for both commercial and non-commercial purposes."
# Its other platforms - URLhaus, MalwareBazaar, ThreatFox - are not here: they are for
# not-for-profit use only, and the terms forbid copies and derivative works of them without
# consent (7.3). Each YARA rule also carries its author's own licence, kept in the table.
#
# Four exports, each the whole list, fetched anonymously (no Auth-Key needed for these):
#   feodo    Feodo Tracker's aggressive C2 list (CSV; frozen since 2026-03-04)
#   sslbl    SSLBL's certificate blacklist (CSV; daily)
#   ja3      SSLBL's JA3 fingerprint list (CSV; frozen since 2021-08-03)
#   yaraify  YARAify's rule archive (a zip of .yar files; rebuilt continuously)
# Small (under 5 MB together), so every build reads all four and replaces all four tables through
# staging; nothing appends. to_tsv.py checks each CSV's row count against its own "# END <n>
# entries" footer, so a cut-off download fails the build rather than shrinking a table.

ABUSECH_UA="${ABUSECH_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# export  table  url  minimum rows (2026-12-03: 7,980 / 11,413 / 97 / 2,080 rules)
abusech_list() {
    cat <<'LIST'
feodo    abuse_ch_feodo_c2          https://feodotracker.abuse.ch/downloads/ipblocklist_aggressive.csv  7900
sslbl    abuse_ch_ssl_certificates  https://sslbl.abuse.ch/blacklist/sslblacklist.csv                   11000
ja3      abuse_ch_ja3_fingerprints  https://sslbl.abuse.ch/blacklist/ja3_fingerprints.csv               97
yaraify  abuse_ch_yara_rules        https://yaraify.abuse.ch/yarahub/yaraify-rules.zip                  1800
LIST
}

# A 'YYYY-MM-DD HH:MM:SS' string to a DateTime; anything else fails the build.
abusech_dt() {
    printf "parseDateTime(%s, '%%Y-%%m-%%d %%H:%%i:%%s', 'UTC')" "$1"
}

# abusech_select <export> <tsv> - the SELECT for clickhouse-local, by position
abusech_select() {
    local export="$1" tsv="$2"
    case "$export" in
        feodo) cat <<SQL
SELECT $(abusech_dt c1) AS first_seen,
       toIPv4(c2) AS ip,
       toUInt16(c3) AS port,
       c4 AS status,
       if(c5 = '', NULL, toDate(c5) + throwIf(NOT match(c5, '^[0-9]{4}-[0-9]{2}-[0-9]{2}\$'), 'last_online not a date')) AS last_online,
       c6 AS malware
FROM file('$tsv', TSV, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String')
SQL
        ;;
        sslbl) cat <<SQL
SELECT $(abusech_dt c1) AS listed_at,
       toFixedString(c2, 40) AS sha1,
       c3 AS reason,
       replaceRegexpOne(c3, ' C&C\$', '') AS malware
FROM file('$tsv', TSV, 'c1 String, c2 String, c3 String')
WHERE throwIf(NOT match(c2, '^[0-9a-f]{40}\$'), 'SSLBL SHA-1 is not 40 hex digits') = 0
SQL
        ;;
        ja3) cat <<SQL
SELECT toFixedString(c1, 32) AS ja3_md5,
       $(abusech_dt c2) AS first_seen,
       $(abusech_dt c3) AS last_seen,
       c4 AS reason
FROM file('$tsv', TSV, 'c1 String, c2 String, c3 String, c4 String')
WHERE throwIf(NOT match(c1, '^[0-9a-f]{32}\$'), 'JA3 is not 32 hex digits') = 0
SQL
        ;;
        yaraify) cat <<SQL
SELECT c1 AS rule_name, c2 AS file, toUInt8(c3) AS rule_index,
       JSONExtract(c4, 'Array(String)') AS modifiers,
       JSONExtract(c5, 'Array(String)') AS tags,
       JSONExtract(c6, 'Array(String)') AS imports,
       c7 AS author, c8 AS date, c9 AS description, c10 AS license,
       c11 AS yarahub_uuid, c12 AS reference_md5, c13 AS reference_link,
       c14 AS matching_tlp, c15 AS sharing_tlp,
       JSONExtract(c16, 'Array(Tuple(key String, value String))') AS meta,
       c17 AS source
FROM file('$tsv', TSV, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String,
     c9 String, c10 String, c11 String, c12 String, c13 String, c14 String, c15 String, c16 String, c17 String')
SQL
        ;;
        *) die "unknown abuse.ch export $export" ;;
    esac
}

# abusech_run - fetch all four, rebuild all four tables, record the build. The lists are small
# and SSLBL's changes daily, so every run rebuilds; there is no "unchanged" short cut.
abusech_run() {
    local src export table url min out records announced updated now stage qid rows
    src="$WORK_DIR/src"
    rm -rf "$src"; mkdir -p "$src"
    : > "$WORK_DIR/exports.tsv"
    while read -r export table url min; do
        [ -n "$export" ] || continue
        out="$src/$export.download"
        curl -fsSL --retry 5 --retry-delay 10 --max-time 600 -A "$ABUSECH_UA" -o "$out" "$url" \
            || die "$export: download of $url failed"
        IFS=$'\t' read -r records announced updated < <(python3 -I "$DATASET_DIR/to_tsv.py" "$export" "$out" "$src/$export.tsv") \
            || die "$export: could not convert $url"
        [[ "$records" =~ ^[0-9]+$ ]] || die "$export: the converter reported no count"
        [ "$records" -ge "$min" ] || die "$export: only $records rows; refusing to replace $table"
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$export" "$table" "$(stat -c %s "$out")" "$records" "$announced" "$updated" \
            >> "$WORK_DIR/exports.tsv"
        log "$export: $(printf "%'d" "$records") rows${updated:+, last updated $updated}"
    done < <(abusech_list)

    # All four staged and checked before any is swapped in.
    now="$(date -u '+%F %T')"
    : > "$WORK_DIR/ledger.tsv"
    while IFS=$'\t' read -r export table bytes records announced updated; do
        stage="$(create_staging "$table")"
        qid="abuse_ch-$export-$(date -u +%s)"
        INSERT_QUERY_ID="$qid" ch_insert_local "$stage" "$(abusech_select "$export" "$src/$export.tsv")" \
            || die "$export: the insert failed"
        rows="$(inserted_rows "$qid")"
        [ "$rows" = "$records" ] || die "$export: parsed $records rows but the insert wrote $rows"
        [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")" = "$records" ] \
            || die "$export: $stage does not hold the $records rows that were inserted"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$export" "${updated:-\\N}" "$bytes" "${announced:-\\N}" "$records" "$rows" "$now" \
            >> "$WORK_DIR/ledger.tsv"
    done < "$WORK_DIR/exports.tsv"
    while IFS=$'\t' read -r export table bytes records announced updated; do
        replace_from_staging "$table" "${table}_staging"
    done < "$WORK_DIR/exports.tsv"
    ch --query "INSERT INTO \`$DB\`.abuse_ch_files (export, last_updated, bytes, announced, records, rows, loaded_at) FORMAT TabSeparated" \
        < "$WORK_DIR/ledger.tsv" || die "the ledger rows did not land"
    rm -rf "$src"
    log "rebuilt: $(cut -f1,6 "$WORK_DIR/ledger.tsv" | tr '\t\n' '= ')"
}
