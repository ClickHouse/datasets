# FAOSTAT: the Food and Agriculture Organization's whole statistical database.
#
# https://bulks-faostat.fao.org/production/datasets_E.json - a catalogue of 69 domains, each a
# zip holding one "normalized" CSV and a few companion lookup files. 1.5 GB compressed, about
# 171 million observations. No key, no registration.
#
# Licence: CC BY 4.0 (https://www.fao.org/contact-us/terms/en/). FAO asks to be cited as the
# source and that nothing imply FAO endorses the user.
#
# ## The shape of a domain
#
# The CSVs are long rather than wide - one row per (area, item, element, year) - which is already
# the shape this collection wants, so there is no unpivoting to do. What varies is the columns:
# most domains have Area, Item, Element, Year, Unit, Value and Flag; the trade matrices have
# Reporter and Partner Countries instead of Area; the household survey domains have Survey and
# Indicator and no Year. Only Element, Unit, Value and Flag appear in all 69.
#
# The loader therefore reads each file's header and zips it against the positional columns into a
# map, from which the common dimensions are pulled by name and the rest kept under the source's
# own column names. The same idea as the BLS loader, for the same reason.
#
# ## The catalogue hands you a reconciliation
#
# `datasets_E.json` carries FileRows for every domain. Most sources do not tell you how many rows
# their file has; this one does, so faostat_datasets keeps both that number and what was loaded
# and the monitor asserts they agree.

FAO_CATALOGUE="${FAO_CATALOGUE:-https://bulks-faostat.fao.org/production/datasets_E.json}"
FAO_UA="${FAO_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
FAO_JOBS="${FAO_JOBS:-4}"              # concurrent downloads against a UN agency's server
FAO_ONLY="${FAO_ONLY:-}"               # restrict to these domain codes, for development

fao_curl() { curl -fsSL --max-time 3600 --retry 5 --retry-delay 15 --retry-all-errors \
                  -A "$FAO_UA" "$@"; }

# fao_catalogue -> "<code>\t<url>\t<rows>\t<updated>\t<name>\t<topic>\t<description>"
fao_catalogue() {
    fao_curl "$FAO_CATALOGUE" | python3 -c '
import json, sys
def clean(s):
    return " ".join(str(s or "").split())
for d in json.load(sys.stdin)["Datasets"]["Dataset"]:
    print("\t".join((d["DatasetCode"], d["FileLocation"],
                     str(d.get("FileRows", "0")).replace(",", ""),
                     (d.get("DateUpdate") or "")[:10],
                     clean(d.get("DatasetName")), clean(d.get("Topic")),
                     clean(d.get("DatasetDescription")))))'
}

# fao_main_csv <zip> -> the name of the data file inside it
#
# Every zip holds one `..._All_Data_(Normalized).csv` plus small lookup files whose names end in
# AreaCodes.csv, Elements.csv, Flags.csv, ItemCodes.csv. Only the first is loaded: the lookups
# are already denormalised into every row of it.
fao_main_csv() {
    unzip -l "$1" 2>/dev/null | awk '/Normalized\)\.csv/ { print $4; exit }'
}

# fao_load <code> <zip> <staging>   streams one domain's CSV through clickhouse local
#
# The CSV is never written to disk: `unzip -p` streams it into clickhouse local's stdin. The
# biggest is the detailed trade matrix at 545 MB compressed to 410 MB, and expanding all 69 at
# once would be 20 GB of scratch for no reason.
fao_load() {
    local code="$1" zip="$2" table="$3" main hdr cols struct n q
    main="$(fao_main_csv "$zip")"
    [ -n "$main" ] || { warn "$code: no normalized CSV in the zip"; return 1; }
    # The header, as a ClickHouse array literal. FAO's column names contain spaces and brackets
    # and nothing that needs escaping; the load fails loudly if that ever changes.
    hdr="$(unzip -p "$zip" "$main" | head -1 | tr -d '\r' | python3 -c '
import csv, sys
names = next(csv.reader(sys.stdin))
print("[" + ",".join("'"'"'" + n.replace("\\\\", "\\\\\\\\").replace("'"'"'", "\\\\'"'"'") + "'"'"'"
                     for n in names) + "]")' )"
    n="$(unzip -p "$zip" "$main" | head -1 | tr -d '\r' | python3 -c 'import csv,sys; print(len(next(csv.reader(sys.stdin))))')"
    [ "${n:-0}" -ge 4 ] || { warn "$code: the header has $n columns"; return 1; }
    cols="[$(seq -s, -f 'c%g' 1 "$n")]"
    struct="$(seq -s', ' -f 'c%g String' 1 "$n")"
    q="$(sed -e "s|__DATASET__|$code|g" -e "s|__FILE__|/dev/stdin|g" \
             -e "s|__HEADER__|$hdr|g" -e "s|__COLS__|$cols|g" -e "s|__STRUCT__|$struct|g" \
             "$DATASET_DIR/extract/observations.sql")"
    unzip -p "$zip" "$main" \
      | clickhouse local --max_threads 8 --max_memory_usage 20000000000 \
            --query "$q FORMAT Native" \
      | ch --min_insert_block_size_rows 20000000 --min_insert_block_size_bytes 2000000000 \
           --query "INSERT INTO \`$DB\`.\`$table\` FORMAT Native"
}

faostat_run() {
    local code url rows updated name topic desc zip obs n
    create_tables
    obs="$(create_staging faostat_observations)"
    fao_catalogue > "$WORK_DIR/catalogue.tsv"
    [ "$(wc -l < "$WORK_DIR/catalogue.tsv")" -gt 50 ] || die "the catalogue came back short"
    log "$(wc -l < "$WORK_DIR/catalogue.tsv") domains"

    : > "$WORK_DIR/loaded.tsv"
    while IFS=$'\t' read -r code url rows updated name topic desc; do
        [ -z "$FAO_ONLY" ] || case " $FAO_ONLY " in *" $code "*) ;; *) continue ;; esac
        zip="$WORK_DIR/$code.zip"
        fao_curl -o "$zip" "$url" || { warn "$code: could not download"; continue; }
        unzip -l "$zip" >/dev/null 2>&1 || { warn "$code: not a zip"; rm -f "$zip"; continue; }
        if fao_load "$code" "$zip" "$obs"; then
            n="$(ch_query "SELECT count() FROM \`$DB\`.\`$obs\` WHERE dataset = '$code'")"
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$code" "$name" "$topic" "$desc" \
                "$rows" "${n:-0}" "$updated" >> "$WORK_DIR/loaded.tsv"
            printf '%s\t%s\n' "$code" "$(stat -c %s "$zip")" >> "$WORK_DIR/bytes.tsv"
            log "$code: $(printf "%'d" "${n:-0}") rows of $(printf "%'d" "${rows:-0}") declared - $name"
        else
            warn "$code: did not load"
        fi
        rm -f "$zip"
    done < "$WORK_DIR/catalogue.tsv"

    replace_from_staging faostat_observations "$obs"
    fao_build_datasets
    log "done: $(table_rows faostat_observations) observations across $(table_rows faostat_datasets) domains"
}

fao_build_datasets() {
    ch_query "DROP TABLE IF EXISTS \`$DB\`.faostat_meta SYNC"
    ch_query "CREATE TABLE \`$DB\`.faostat_meta
              (code String, name String, topic String, description String,
               rows_declared UInt64, rows_loaded UInt64, updated String)
              ENGINE = MergeTree ORDER BY code SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file faostat_meta "$WORK_DIR/loaded.tsv" TSV
    ch_query "DROP TABLE IF EXISTS \`$DB\`.faostat_bytes SYNC"
    ch_query "CREATE TABLE \`$DB\`.faostat_bytes (code String, bytes UInt64)
              ENGINE = MergeTree ORDER BY code SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file faostat_bytes "$WORK_DIR/bytes.tsv" TSV
    full_load faostat_datasets "
        SELECT m.code AS code, m.name AS name, m.topic AS topic, m.description AS description,
               m.rows_declared AS rows_declared, m.rows_loaded AS rows_loaded,
               toUInt16(y.first) AS first_year, toUInt16(y.last) AS last_year,
               toDate(parseDateTimeBestEffortOrZero(m.updated)) AS updated,
               b.bytes AS bytes, now() AS loaded_at
        FROM \`$DB\`.faostat_meta AS m
        LEFT JOIN \`$DB\`.faostat_bytes AS b ON b.code = m.code
        LEFT JOIN (SELECT dataset, minIf(year, year > 0) AS first, max(year) AS last
                   FROM \`$DB\`.faostat_observations GROUP BY dataset) AS y ON y.dataset = m.code"
    ch_query "DROP TABLE \`$DB\`.faostat_meta SYNC"
    ch_query "DROP TABLE \`$DB\`.faostat_bytes SYNC"
}
