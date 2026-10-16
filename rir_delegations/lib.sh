# RIR delegated statistics: the five Regional Internet Registries' daily allocation files.
#
#   AFRINIC   https://ftp.afrinic.net/pub/stats/afrinic/<year>/
#   APNIC     https://ftp.apnic.net/stats/apnic/<year>/
#   ARIN      https://ftp.arin.net/pub/stats/arin/archive/<year>/   + a flat current directory
#   LACNIC    https://ftp.lacnic.net/pub/stats/lacnic/archive/<year>/ + a flat current directory
#   RIPE NCC  https://ftp.ripe.net/pub/stats/ripencc/<year>/
#
# Five registries x ~23 years x ~365 days is about 40,000 files. Nothing about their naming is
# consistent: the files may be plain, .gz or .bz2, they may or may not have an -extended variant
# (which adds the opaque holder id, and only exists from about 2011), and ARIN and LACNIC keep the
# recent months in a flat directory and everything older under archive/<year>/. Rather than encode
# all of that, the loader *lists* each year directory once and takes the filenames it finds,
# preferring extended over plain and compressed over not. A listing is cached for a day.

RIR_REGISTRIES="${RIR_REGISTRIES:-afrinic apnic arin lacnic ripencc}"
RIR_JOBS="${RIR_JOBS:-6}"
RIR_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 600 -L)

# rir_dirs <registry> - every directory that may hold daily files, newest-bearing last.
rir_dirs() {
    local r="$1" y base archive="" flat=""
    case "$r" in
        afrinic) base="https://ftp.afrinic.net/pub/stats/afrinic" ;;
        apnic)   base="https://ftp.apnic.net/stats/apnic" ;;
        arin)    base="https://ftp.arin.net/pub/stats/arin"; archive="$base/archive"; flat="$base/" ;;
        lacnic)  base="https://ftp.lacnic.net/pub/stats/lacnic"; archive="$base/archive"; flat="$base/" ;;
        ripencc) base="https://ftp.ripe.net/pub/stats/ripencc" ;;
        *) die "unknown registry: $r" ;;
    esac
    for y in $(seq 1998 "$(date -u +%Y)"); do
        printf '%s/%s/\n' "${archive:-$base}" "$y"
    done
    [ -z "$flat" ] || printf '%s\n' "$flat"
}

# rir_index <registry> - "<YYYYMMDD><TAB><extended 0|1><TAB><url>" for every day the registry
# published, newest listing wins. Cached for a day; building it is ~25 directory listings.
rir_index() {
    local r="$1" d
    # Separate statements, deliberately: with `set -u` bash expands every word of a `local`
    # before it performs any of its assignments, so `local a="$1" b="$a"` is an
    # unbound-variable error - or worse, silently picks up a global of the same name.
    local f="$STATE_DIR/index-$r.tsv"
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 86400 ]; then
        echo "$f"; return 0
    fi
    : > "$f.tmp"
    for d in $(rir_dirs "$r"); do
        "${RIR_CURL[@]}" "$d" 2>/dev/null \
        | grep -oE "delegated-$r(-extended)?-[0-9]{8}(\.gz|\.bz2)?" \
        | sort -u \
        | awk -v dir="$d" -v OFS='\t' '
            { ext = ($0 ~ /-extended-/) ? 1 : 0
              match($0, /[0-9]{8}/); day = substr($0, RSTART, 8)
              # Prefer extended over plain, and compressed over plain: fewer bytes for the same rows.
              comp = ($0 ~ /\.(gz|bz2)$/) ? 1 : 0
              score = ext * 2 + comp
              if (!(day in best) || score > bestscore[day]) { best[day] = dir $0; bestscore[day] = score; bestext[day] = ext }
            }
            END { for (day in best) print day, bestext[day], best[day] }' >> "$f.tmp" || true
    done
    # One day can be listed by both the archive and the flat directory; the better score wins.
    sort -k1,1 -k2,2nr "$f.tmp" | awk -F'\t' '!seen[$1]++' | sort > "$f"
    rm -f "$f.tmp"
    echo "$f"
}

# rir_months <registry> - "<YYYYMM>" for every month the index has at least one day of.
rir_months() {
    local f; f="$(rir_index "$1")" || return 1
    cut -f1 "$f" | cut -c1-6 | sort -u
}

# The parse. The format is pipe separated with no quoting and a variable number of fields:
#
#   registry|cc|type|start|value|date|status[|opaque-id[|extensions...]]
#
# The first line is a version header ("2|ripencc|...") and the next three are summaries
# ("ripencc|*|ipv4|*|100916|summary"); both are dropped. Reading the lines as LineAsString and
# splitting in SQL rather than using the CSV reader with a '|' delimiter is deliberate - the
# number of fields genuinely varies between the plain and extended formats and between registries,
# and splitByChar does not care, while a declared column list does.
#
# Every output column is aliased to its target name: ch_insert_local moves rows as FORMAT Native,
# which matches columns by *name*. An unaliased expression matches nothing and inserts silently.
rir_select() {
    cat <<'SQL'
WITH splitByChar('|', line) AS f,
     f[3] AS rtype,
     f[4] AS start_s,
     toUInt64OrZero(f[5]) AS val,
     if(match(f[6], '^(19[7-9][0-9]|20[0-9]{2})(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])$'),
        toDateOrNull(substring(f[6], 1, 4) || '-' || substring(f[6], 5, 2) || '-' || substring(f[6], 7, 2)),
        NULL) AS cand
SELECT
    rtype AS resource_type,
    if(rtype = 'asn', toIPv6('::'), toIPv6(if(position(start_s, ':') > 0, start_s, '::ffff:' || start_s))) AS start_ip,
    -- AFRINIC's older files write 32-bit AS numbers in "asdot" notation: AS327681 appears as
    -- "5.1", meaning 5 * 65536 + 1. toUInt32OrZero of that is 0, which would have silently
    -- collapsed every 32-bit ASN in those years onto AS0.
    if(rtype != 'asn', 0,
       if(position(start_s, '.') > 0,
          toUInt32OrZero(splitByChar('.', start_s)[1]) * 65536 + toUInt32OrZero(splitByChar('.', start_s)[2]),
          toUInt32OrZero(start_s))) AS start_asn,
    toDate(parseDateTimeBestEffortOrZero(extract(_file, '[0-9]{8}'))) AS snapshot_date,
    f[1] AS registry,
    f[2] AS country,
    val AS value,
    multiIf(rtype = 'ipv6', toUInt8(val),
            rtype = 'ipv4' AND bitCount(val) = 1, toUInt8(32 - toUInt8(log2(val))),
            toUInt8(0)) AS prefix_length,
    -- The date is YYYYMMDD with no separators, which parseDateTimeBestEffort reads - but it
    -- returns a DateTime32, and DateTime32 *saturates*. APNIC published "22070816" for
    -- 208.81.116.0 (a typo for 2007) in 59 daily files of 2016, and through that path it became
    -- 2106-02-07: not a parse failure, not a null, a plausible-looking date in the future that
    -- every "when was this delegated" query would have believed. The same saturation turned
    -- "19690101" into 1970-01-01, which is indistinguishable from the registries' own placeholder
    -- for an unknown date - 2,830 rows carry a literal 19700101 on purpose and must stay.
    --
    -- So: a strict shape, then a round-trip. The round-trip is what rejects a date that parses
    -- but is not real - "20150229" and "20070800" both used to come back as some *other* day -
    -- and anything that does not survive it is NULL rather than a guess.
    if(formatDateTime(cand, '%Y%m%d') = f[6], cand, NULL) AS delegated,
    f[7] AS status,
    if(length(f) >= 8, f[8], '') AS opaque_id,
    if(length(f) >= 9, arrayStringConcat(arraySlice(f, 9), '|'), '') AS extensions
FROM file('__GLOB__', LineAsString)
WHERE length(f) >= 7 AND f[7] != 'summary' AND rtype IN ('ipv4', 'ipv6', 'asn')
SQL
}

# rir_ledger_days <registry> <YYYYMM> - the days of that month already loaded, as YYYYMMDD.
rir_ledger_days() {
    ch_query "SELECT arrayStringConcat(arrayMap(d -> formatDateTime(d, '%Y%m%d'), days), ' ')
              FROM \`$DB\`.rir_delegation_files FINAL
              WHERE registry = '$1' AND month = toDate('${2:0:4}-${2:4:2}-01')" 2>/dev/null || true
}

# rir_load_unit <registry> <YYYYMM>
# Loads only the days of that month the ledger does not already have, and appends them. The
# current month gains a file every morning, so this is called again and again on the same month;
# doing it by difference rather than by reload is what keeps the data table free of duplicates
# without a ReplacingMergeTree - and a Replacing engine here would be a trap, because the sort key
# would have to be unique across eleven billion rows for it to be anything but a silent eraser.
rir_load_unit() {
    local r="$1" ym="$2" idx dir n=0 ext=0 day e url have fetched=()
    local month_start="${ym:0:4}-${ym:4:2}-01"
    idx="$(rir_index "$r")" || { warn "$r: no index"; return 1; }
    have="$(rir_ledger_days "$r" "$ym")"

    dir="$WORK_DIR/$r-$ym"; rm -rf "$dir"; mkdir -p "$dir"
    while IFS=$'\t' read -r day e url; do
        [ -n "$url" ] || continue
        [[ " $have " == *" $day "* ]] && continue
        # The snapshot date is read back out of the file name, so the name carries that and nothing
        # else that looks like a date - but the suffix is kept, so ClickHouse still decompresses by
        # extension.
        local suffix=""
        case "$url" in *.gz) suffix=.gz ;; *.bz2) suffix=.bz2 ;; esac
        if "${RIR_CURL[@]}" "$url" -o "$dir/$day$suffix" 2>/dev/null; then
            fetched+=("$day"); ext=$((ext + e))
        else
            warn "$r $ym: $day could not be fetched"
        fi
    done < <(awk -F'\t' -v m="$ym" 'substr($1,1,6) == m' "$idx")

    n=${#fetched[@]}
    [ "$n" -gt 0 ] || { rm -rf "$dir"; return 0; }

    local qid="rir-$r-$ym-$(date -u +%s)"
    local sel; sel="$(rir_select | sed "s#__GLOB__#$dir/*#")"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local rir_delegations "$sel"; then
        warn "$r $ym: insert failed"
        drop_parts_of rir_delegations "$qid"
        rm -rf "$dir"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"

    # The ledger row is rewritten whole: previous days plus the ones just loaded. ReplacingMergeTree
    # on (registry, month) keeps the newest. arraySort(arrayDistinct(...)) because a day fetched
    # twice must not be counted twice - the reconciliation this table exists for would stop meaning
    # anything if it could.
    local prev_rows prev_ext days_sql d
    prev_rows="$(ch_query "SELECT rows_loaded FROM \`$DB\`.rir_delegation_files FINAL
                           WHERE registry = '$r' AND month = toDate('$month_start')" 2>/dev/null)"
    prev_ext="$(ch_query "SELECT extended FROM \`$DB\`.rir_delegation_files FINAL
                          WHERE registry = '$r' AND month = toDate('$month_start')" 2>/dev/null)"
    days_sql=""
    for d in $(printf '%s\n' "${fetched[@]}" ${have}); do
        [ -n "$d" ] || continue
        days_sql="$days_sql${days_sql:+, }toDate('${d:0:4}-${d:4:2}-${d:6:2}')"
    done
    ch_query "INSERT INTO \`$DB\`.rir_delegation_files (registry, month, days, extended, rows_loaded)
              SELECT '$r', toDate('$month_start'), arraySort(arrayDistinct([$days_sql])),
                     ${prev_ext:-0} + $ext, ${prev_rows:-0} + $rows" >/dev/null
    rm -rf "$dir"
    log "$r $ym: $n new day(s), $(printf "%'d" "$rows") rows"
}
