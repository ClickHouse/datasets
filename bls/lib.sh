# The Bureau of Labor Statistics' complete time series archive.
#
# https://download.bls.gov/pub/time.series - sixty-six survey directories, about 1,700 flat files,
# 57 GB. It is the whole of BLS's published output: the CPI, payroll employment, the household
# survey, JOLTS, producer prices, productivity, the employment cost index, the injury and illness
# surveys, average prices for groceries. Public domain, no key, no registration.
#
# This is the dataset FRED is mostly made of. FRED itself cannot be republished - its terms of use
# forbid incorporating its content "in any database, compilation, archive, cache, or other
# medium" - but the underlying federal statistics are in the public domain at their source, and
# this is that source for everything FRED labels "U.S. Bureau of Labor Statistics".
#
# ## The shape of a survey directory
#
# Each survey `xx` publishes, by convention and with no exceptions worth coding around:
#
#   xx.data.0.Current, xx.data.N.<subject>   the observations, five columns
#   xx.series                                one row per series; its columns are the survey's own
#   xx.<dimension>                           a small mapping file per dimension: xx.area, xx.item
#   xx.txt, xx.contacts                      documentation, not loaded
#
# The data files overlap. `.data.0.Current` holds recent years for every series and the numbered
# files hold the whole history split by subject, so concatenating them double-counts the recent
# past - 28,818 rows of the CPI's all-items file alone. The staging table is a ReplacingMergeTree
# keyed on (survey, series_id, year, period), so the compaction before the swap removes them; the
# duplicates were verified identical before this was relied on.
#
# ## Why the files are cached
#
# BLS serves this at 140 MB/s from a CDN, so a full re-download is seven minutes and tempting. It
# is still 57 GB of a public agency's bandwidth for the sake of the few files that changed since
# yesterday, and the directory listing gives the size and the modification time of every file for
# the cost of one request per survey. So the listing is the authority: a file whose size and
# timestamp match what the ledger recorded is read from $STATE_DIR/files and not fetched. A first
# run downloads everything; a daily run after it downloads the handful of files BLS touched.
#
# The listing's timestamps are naive and are US Eastern - 11/10/2026 8:30 AM against a
# Last-Modified of Tue, 10 Nov 2026 13:30:00 GMT for the same file.

BLS_BASE="${BLS_BASE:-https://download.bls.gov/pub/time.series}"
# BLS blocks requests without a descriptive User-Agent, and asks for a contact address in it.
BLS_UA="${BLS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
BLS_PAUSE="${BLS_PAUSE:-0.3}"          # between requests; this is a public service, not a CDN we pay for
BLS_SURVEYS="${BLS_SURVEYS:-}"         # restrict to these, for development
BLS_CACHE=""                           # set by bls_init

# Directories under pub/time.series that are not surveys: `compressed` holds the tape-format
# documentation, `sdmx` and `esbr` are other services' staging areas with no .series file.
BLS_NOT_SURVEYS=" compressed sdmx esbr "

bls_init() {
    BLS_CACHE="$STATE_DIR/files"
    mkdir -p "$BLS_CACHE"
}

# bls_staging <table> <name>   like create_staging, but keeps an existing one
bls_staging() {
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.\`$2\` AS \`$DB\`.\`$1\`"
}

bls_curl() { curl -fsSL --max-time 1800 --retry 5 --retry-delay 10 --retry-all-errors -A "$BLS_UA" "$@"; }

# bls_survey_list -> the survey codes, one per line
#
# IIS writes the index as <A HREF="/pub/time.series/cu/">cu</A>, uppercase HREF and all.
bls_survey_list() {
    if [ -n "$BLS_SURVEYS" ]; then printf '%s\n' $BLS_SURVEYS; return 0; fi
    bls_curl "$BLS_BASE/" \
      | grep -o 'HREF="/pub/time.series/[a-z0-9_]*/"' | sed 's|.*series/||;s|/"||' | sort -u \
      | while read -r s; do case "$BLS_NOT_SURVEYS" in *" $s "*) ;; *) echo "$s" ;; esac; done
}

# bls_listing <survey> -> "<file>\t<bytes>\t<modified as epoch>" for every file in the directory
#
# The listing is IIS's: "11/10/2026  8:30 AM     49295740 cu.data.0.Current", with "<dir>" where
# the size would be for a subdirectory. Nothing else in the line, so five awk fields.
bls_listing() {
    bls_curl "$BLS_BASE/$1/" \
      | sed -e 's/<br>/\n/g' -e 's/<[^>]*>//g' -e 's/&lt;dir&gt;//' \
      | awk -v OFS='\t' 'NF >= 5 && $3 ~ /^(AM|PM)$/ && $4 ~ /^[0-9]+$/ { print $5, $4, $1" "$2" "$3 }' \
      | while IFS=$'\t' read -r f b t; do
            printf '%s\t%s\t%s\n' "$f" "$b" "$(TZ=America/New_York date -d "$t" +%s 2>/dev/null || echo 0)"
        done
}

# bls_kind <survey> <file> -> data | series | <dimension> | skip
#
# Everything that is not documentation is one of the three shapes the loader knows. A dimension
# file is "<survey>.<something>" where something is not "data.*", "series" or a known document,
# and the dimension is that suffix - `cu.area` is the area dimension, `jt.dataelement` the data
# element. bls_codes stores it under that name and bls_series' attrs keys match it with `_code`
# removed.
bls_kind() {
    local s="$1" f="$2" rest="${2#"$1".}"
    case "$f" in
        "$s".data.*)                                  echo data ;;
        "$s".series)                                  echo series ;;
        "$s".txt|"$s".contacts|"$s".*.txt|README*|*.pdf|*.htm|*.html) echo skip ;;
        "$s".*)  case "$rest" in *.*) echo skip ;; *) echo "$rest" ;; esac ;;
        *)                                            echo skip ;;
    esac
}

# bls_cached <survey> <file> <bytes> <epoch>
# True when the local copy matches the listing exactly. Size alone is not enough - BLS revises a
# file in place and the new one is often the same length - and the timestamp alone is not either,
# because a download interrupted half way leaves a file younger than the source.
bls_cached() {
    local p="$BLS_CACHE/$1/$2"
    [ -f "$p" ] && [ "$(stat -c %s "$p")" = "$3" ] && [ "$(stat -c %Y "$p")" = "$4" ]
}

# bls_fetch <survey> <file> <bytes> <epoch> -> prints the local path
#
# The source's own timestamp is stamped onto the local file, which is what makes bls_cached work
# across runs without a separate index.
bls_fetch() {
    local s="$1" f="$2" bytes="$3" epoch="$4" p="$BLS_CACHE/$1/$2"
    if bls_cached "$s" "$f" "$bytes" "$epoch"; then printf '%s\n' "$p"; return 0; fi
    mkdir -p "$BLS_CACHE/$s"
    bls_curl -o "$p.tmp" "$BLS_BASE/$s/$f" || { rm -f "$p.tmp"; die "could not download $s/$f"; }
    [ "$(stat -c %s "$p.tmp")" = "$bytes" ] \
        || { rm -f "$p.tmp"; die "$s/$f: got $(stat -c %s "$p.tmp" 2>/dev/null || echo 0) bytes, the listing said $bytes"; }
    mv "$p.tmp" "$p"
    [ "$epoch" = 0 ] || touch -d "@$epoch" "$p"
    sleep "$BLS_PAUSE"
    printf '%s\n' "$p"
}

# bls_header <path> -> a ClickHouse array literal of the file's column names
#
# Every series and mapping file names its own columns and no two surveys agree, so the header is
# read here and substituted into the extract query, which zips it against each split line. The
# names are padded like every other field in these files, hence the trim; the quoting is the
# whole quoting, so the literal is built with backslash escapes and nothing escapes it again.
bls_header() {
    head -1 "$1" | tr -d '\r' | awk -F'\t' '{
        out = "["
        for (i = 1; i <= NF; i++) {
            v = $i
            gsub(/^ +| +$/, "", v)
            gsub(/\\/, "\\\\", v)
            gsub(/'"'"'/, "\\'"'"'", v)
            out = out (i > 1 ? "," : "") "'"'"'" v "'"'"'"
        }
        print out "]"
    }'
}

# bls_fields <path> -> the first line's fields, trimmed, one per line
bls_fields() { head -1 "$1" | tr -d '\r' | tr '\t' '\n' | sed 's/^ *//;s/ *$//'; }

# bls_code_header <path> -> the array literal to zip a mapping file's columns against
#
# Not every mapping file has a header row. `cf.datatype` is one line - "8  Fatal injuries
# (count)" - and nothing marks it as data rather than as a heading, so a loader that always skips
# the first line loses the only row and inserts nothing. A header's first field is always the
# dimension with `_code` on the end, or the bare word `period`; this says so, and where there is
# no header it invents one, which also makes the extract's "drop the line that equals the header"
# filter drop nothing.
bls_code_header() {
    local first n
    first="$(bls_fields "$1" | head -1)"
    case "$first" in
        *_code|period) bls_header "$1"; return 0 ;;
    esac
    n="$(bls_fields "$1" | wc -l)"
    awk -v n="$n" 'BEGIN{ printf "["; for (i = 1; i <= n; i++)
        printf "%s%s", (i > 1 ? "," : ""), (i == 1 ? "'"'"'code'"'"'" : i == 2 ? "'"'"'name'"'"'" : "'"'"'c" i "'"'"'"); print "]" }'
}

# bls_fixed_width <path> -> true when a mapping file is columns of text lined up with spaces
# rather than tab-separated. Thirteen files out of 1,700, all last revised in the 1990s.
bls_fixed_width() { ! head -1 "$1" | grep -q "$(printf '\t')"; }

# bls_fw_fields <path> -> the first line's fields, splitting on runs of two or more spaces
bls_fw_fields() { head -1 "$1" | tr -d '\r' | sed -E 's/^ +//; s/ +$//; s/ {2,}/\n/g'; }

# bls_fw_readable <path> -> true when a fixed-width mapping file can still be read
#
# `ec.group` is columns lined up with spaces and otherwise ordinary: a header row, one code and
# one name per line. Splitting on runs of two or more spaces reads it exactly.
#
# The twelve files from the two collective bargaining surveys cannot be read that way and are
# not read at all. They open with a title line, then a header whose two columns are separated by
# a single space, then a rule of dashes, and their descriptions wrap onto continuation lines
# with no key - four kilobytes of 1995 typesetting. Their surveys' series and observations load
# normally; what is missing is the names of six dimensions' codes, which stay in
# bls_series.attrs as codes. The monitor asserts the list of unread files does not grow.
#
# The test is the header: a mapping file's first column is always the dimension with `_code` on
# the end, and a file that opens with a title does not have one.
bls_fw_readable() { case "$(bls_fw_fields "$1" | head -1)" in *_code) return 0 ;; *) return 1 ;; esac; }

# bls_data_struct <path> -> the file() structure for a data file, every column a String
#
# Named from the header rather than assumed, so the seven-column collective bargaining files do
# not quietly put their `cont_break` flag in the footnote column. The `c_` prefix keeps the source
# names out of the way of the output aliases.
bls_data_struct() { bls_fields "$1" | awk '{ printf "%sc_%s String", (NR > 1 ? ", " : ""), $0 }'; }

# bls_ledger_add <survey> <file> <kind> <bytes> <epoch> <rows>
# bls_ledger_flush
#
# Buffered, and that is not premature. An insert against this disk costs about a second whatever
# it contains - a part is a handful of objects to create on R2 - so a row per file would be
# 1,700 seconds of waiting and 1,700 one-row parts to merge afterwards. One insert per survey is
# the same information for a sixtieth of the cost.
bls_ledger_add() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$WORK_DIR/ledger.tsv"
}
bls_ledger_flush() {
    [ -s "$WORK_DIR/ledger.tsv" ] || return 0
    ch --query "INSERT INTO \`$DB\`.bls_files (survey, file, kind, bytes, modified, rows) FORMAT TSV" \
        < "$WORK_DIR/ledger.tsv"
    rm -f "$WORK_DIR/ledger.tsv"
}

# bls_load_file <survey> <path> <kind> <staging table>
#
# clickhouse local parses, the writer stores, and nothing lands on disk in between. The row count
# comes out of query_log rather than being counted afterwards, because the thing that goes wrong
# with a loader is not an error - it is an insert that returns zero having written nothing.
bls_load_file() {
    local s="$1" path="$2" kind="$3" table="$4" q qid
    # Big blocks: the default would cut a 50-million-row file into several parts, and every part
    # is its own set of objects to write now and to merge later.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    local struct fn
    case "$kind" in
        aspect) struct="$(bls_data_struct "$path")"
                case ",$(bls_fields "$path" | tr '\n' ',')" in
                    *,footnote_codes,*) fn="trim(both ' ' FROM c_footnote_codes)" ;;
                    *)                  fn="''" ;;
                esac
                q="$(sed -e "s|__SURVEY__|$s|g" -e "s|__FILE__|$path|g" \
                         -e "s|__STRUCT__|$struct|g" -e "s|__FOOTNOTE__|$fn|g" \
                         "$DATASET_DIR/extract/aspects.sql")" ;;
        data)   struct="$(bls_data_struct "$path")"
                case "$struct" in c_series_id\ *) ;; *) die "$s: $(basename "$path") does not start with a series_id column" ;; esac
                case ",$(bls_fields "$path" | tr '\n' ',')" in
                    *,footnote_codes,*) fn="trim(both ' ' FROM c_footnote_codes)" ;;
                    *)                  fn="''" ;;
                esac
                q="$(sed -e "s|__SURVEY__|$s|g" -e "s|__FILE__|$path|g" \
                         -e "s|__STRUCT__|$struct|g" -e "s|__FOOTNOTE__|$fn|g" \
                         "$DATASET_DIR/extract/observations.sql")" ;;
        series) q="$(sed -e "s|__SURVEY__|$s|g" -e "s|__FILE__|$path|g" \
                         -e "s|__HEADER__|$(bls_header "$path")|g" "$DATASET_DIR/extract/series.sql")" ;;
        *)      local split="splitByChar('\\t', replaceAll(line, '\\r', ''))" hdr
                if bls_fixed_width "$path"; then
                    split="splitByRegexp('  +', trim(both ' ' FROM replaceAll(line, '\\r', '')))"
                    hdr="$(bls_fw_fields "$path" | awk '{ printf "%s'"'"'%s'"'"'", (NR > 1 ? "," : "["), $0 } END { print "]" }')"
                else
                    hdr="$(bls_code_header "$path")"
                fi
                q="$(sed -e "s|__SURVEY__|$s|g" -e "s|__FILE__|$path|g" -e "s|__DIMENSION__|$kind|g" \
                         -e "s|__SPLIT__|$split|g" \
                         -e "s|__HEADER__|$hdr|g" "$DATASET_DIR/extract/codes.sql")" ;;
    esac
    qid="bls-$s-$(basename "$path")-$$"
    # A file that yields nothing is not an error. `cc.sector` is a header and a blank line;
    # several of the discontinued surveys ship a data file BLS has since emptied. The client
    # refuses an empty Native stream with NO_DATA_TO_INSERT, which is the one failure here that
    # means "there was nothing to do" rather than "something is wrong".
    local err
    if ! err="$(INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$q" \
                    --max_threads 16 --max_memory_usage 20000000000 2>&1 >/dev/null)"; then
        case "$err" in
            *NO_DATA_TO_INSERT*) echo 0; return 0 ;;
            *) log "$err"; die "$s: $(basename "$path") did not load" ;;
        esac
    fi
    inserted_rows "$qid"
}

# bls_load_survey <survey> <obs staging> <series staging>
#
# Mapping files first, then the series, then the data: bls_codes has to be complete before the
# labels are built at the end, and it costs nothing to keep the order honest here too.
bls_load_survey() {
    local s="$1" obs="$2" ser="$3"
    local file bytes epoch kind path rows n=0 total=0 files=0 bytes_sum=0
    while IFS=$'\t' read -r file bytes epoch; do
        kind="$(bls_kind "$s" "$file")"
        [ "$kind" != skip ] || continue
        path="$(bls_fetch "$s" "$file" "$bytes" "$epoch")"
        # Two surveys name a mapping file as if it were data: `hs.data.type` and `sh.data.type`
        # are the data-type dimension, not observations, and they are the only files in 1,700
        # whose name lies about their shape. The header settles it - a data file's first column
        # is always series_id - and the dimension is the rest of the name with the dot that
        # separates it turned into the underscore the series files use.
        if [ "$kind" = data ] && [ "$(bls_fields "$path" | head -1)" != series_id ]; then
            kind="$(printf '%s' "${file#"$s".}" | tr '.' '_')"
            log "$s/$file: named like data, shaped like the $kind mapping file"
        fi
        # And one file in twelve surveys is the other way round: `<survey>.aspect` sits among
        # the mapping files and holds standard errors keyed by series, year and period. The same
        # test settles it - a first column called series_id means the file is about observations
        # rather than about codes - and it goes to bls_aspects.
        if [ "$kind" != data ] && [ "$kind" != series ] \
           && [ "$(bls_fields "$path" | head -1)" = series_id ]; then
            kind=aspect
        fi
        if [ "$kind" != data ] && [ "$kind" != series ] && [ "$kind" != aspect ] \
           && bls_fixed_width "$path" && ! bls_fw_readable "$path"; then
            log "$s/$file: fixed-width with no header, not loaded"
            bls_ledger_add "$s" "$file" "fixed-width" "$bytes" "$epoch" 0
            n=$((n + 1)); continue
        fi
        case "$kind" in
            data)   rows="$(bls_load_file "$s" "$path" data "$obs")"
                    files=$((files + 1)); bytes_sum=$((bytes_sum + bytes)) ;;
            series) rows="$(bls_load_file "$s" "$path" series "$ser")" ;;
            aspect) rows="$(bls_load_file "$s" "$path" aspect bls_aspects_staging)" ;;
            *)      rows="$(bls_load_file "$s" "$path" "$kind" bls_codes_staging)" ;;
        esac
        [ "${rows:-0}" -gt 0 ] || warn "$s/$file: no rows"
        bls_ledger_add "$s" "$file" "$kind" "$bytes" "$epoch" "${rows:-0}"
        total=$((total + rows)); n=$((n + 1))
    done < <(bls_listing "$s" | sort -t$'\t' -k1,1)
    bls_ledger_flush
    [ "$n" -gt 0 ] || { warn "$s: nothing to load"; return 0; }
    log "$s: $n files, $(printf "%'d" "$total") rows"
    printf '%s\t%s\n' "$files" "$bytes_sum" > "$STATE_DIR/survey-$s"
}

# bls_titles - the first line of each survey's .txt, which is its name
#
# Six surveys publish no .txt and three of the index's entries are not surveys at all, so this is
# allowed to come back empty and bls_surveys falls back to the survey code.
bls_title() {
    local t
    t="$(bls_curl -r 0-400 "$BLS_BASE/$1/$1.txt" 2>/dev/null | tr -d '\r' | sed -n '1p' | sed 's/^[ \t]*//;s/[ \t]*$//')" || true
    case "$t" in ''|'<'*) echo "$1" ;; *) printf '%s\n' "$t" ;; esac
}

# bls_build_series <stage1>
#
# The second pass over the series, and the only derived thing in this dataset. Thirty-four of the
# sixty-six surveys publish no series_title column, so 167 of the 184 million series arrive with
# no description at all - only the codes they are built from. This joins each of those codes to
# its name in bls_codes and writes the result into `label`.
#
# The lookup is a map held in memory for the scan, and it is built per survey rather than once -
# which is the difference between minutes and never finishing. One map over the whole of
# bls_codes, probed twice for each attribute of each of 184 million series, had written 295,000
# rows after nineteen minutes. Per survey the map is a few thousand entries, and
# the surveys with by far the most series - the injury ones, 53 million each - have among the
# smallest code tables of all.
#
# A key is the attribute name with `_code` removed, and a second candidate with the underscores
# removed as well, because a few surveys spell the same dimension `data_type` in the series file
# and `datatype` in the mapping file. A code that resolves to nothing is dropped from the label
# rather than printed raw.
bls_build_series() {
    local stage="$1" sv
    local staging; staging="$(create_staging bls_series)"
    for sv in $(ch_query "SELECT DISTINCT survey FROM \`$DB\`.\`$stage\` ORDER BY survey"); do
        ch_query "
            INSERT INTO \`$DB\`.\`$staging\`
            WITH (SELECT mapFromArrays(groupArray(dimension || '|' || code), groupArray(name))
                  FROM \`$DB\`.bls_codes WHERE survey = '$sv') AS names
            SELECT
                survey, series_id, title,
                if(title != '', title,
                   arrayStringConcat(arrayFilter(x -> x != '', arrayMap(k ->
                       coalesce(
                           nullIf(names[replaceRegexpOne(k, '_code\$', '') || '|' || attrs[k]], ''),
                           nullIf(names[replaceAll(replaceRegexpOne(k, '_code\$', ''), '_', '') || '|' || attrs[k]], ''),
                           ''),
                       mapKeys(attrs))), ', ')) AS label,
                begin_year, begin_period, end_year, end_period, footnotes, attrs
            FROM \`$DB\`.\`$stage\` WHERE survey = '$sv'" --max_memory_usage 40000000000
    done
    replace_from_staging bls_series "$staging" move
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
}

# bls_run - the whole load.
bls_run() {
    local s obs ser surveys title files bytes
    bls_init
    create_tables
    surveys="$(bls_survey_list)"
    [ -n "$surveys" ] || die "the survey index came back empty"
    log "$(wc -w <<<"$surveys") surveys"

    # Not create_staging: that drops what is there, and these tables are the resume point. A run
    # that died after forty surveys keeps them, and the loop below skips what is already in them.
    obs=bls_observations_staging; ser=bls_series_stage1
    bls_staging bls_observations "$obs"
    bls_staging bls_series "$ser"
    bls_staging bls_codes bls_codes_staging
    bls_staging bls_aspects bls_aspects_staging

    for s in $surveys; do
        if [ "${BLS_RESUME:-1}" = 1 ] && [ -f "$STATE_DIR/survey-$s" ] \
           && [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$obs\` WHERE survey = '$s'")" -gt 0 ]; then
            log "$s: already staged"
            continue
        fi
        bls_load_survey "$s" "$obs" "$ser"
    done

    log "swapping bls_codes"
    replace_from_staging bls_codes bls_codes_staging
    log "swapping bls_aspects"
    replace_from_staging bls_aspects bls_aspects_staging
    log "building the series labels"
    bls_build_series "$ser"
    log "swapping bls_observations"
    REPLACE_MODE=move replace_from_staging bls_observations "$obs"

    log "rebuilding bls_surveys"
    : > "$WORK_DIR/surveys.tsv"
    for s in $surveys; do
        read -r files bytes < <(tr '\t' ' ' < "$STATE_DIR/survey-$s" 2>/dev/null || echo "0 0")
        title="$(bls_title "$s")"
        printf '%s\t%s\t%s\t%s\n' "$s" "$title" "${files:-0}" "${bytes:-0}" >> "$WORK_DIR/surveys.tsv"
    done
    ch_query "DROP TABLE IF EXISTS \`$DB\`.bls_survey_meta"
    ch_query "CREATE TABLE \`$DB\`.bls_survey_meta (survey String, title String, files UInt16, bytes UInt64)
              ENGINE = MergeTree ORDER BY survey SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file bls_survey_meta "$WORK_DIR/surveys.tsv" TSV
    # Counted with two GROUP BYs and joined, not with a subquery per column: ClickHouse has no
    # correlated subqueries, and a scalar subquery referring to the outer row is a parse error
    # rather than a slow query.
    full_load bls_surveys "
        SELECT m.survey AS survey, m.title AS title,
               toUInt32(s.series) AS series, o.observations AS observations,
               toUInt16(o.first_year) AS first_year, toUInt16(o.last_year) AS last_year,
               m.files AS files, m.bytes AS bytes, now() AS loaded_at
        FROM \`$DB\`.bls_survey_meta AS m
        LEFT JOIN (SELECT survey, count() AS observations, min(year) AS first_year,
                          max(year) AS last_year
                   FROM \`$DB\`.bls_observations GROUP BY survey) AS o ON o.survey = m.survey
        LEFT JOIN (SELECT survey, count() AS series
                   FROM \`$DB\`.bls_series GROUP BY survey) AS s ON s.survey = m.survey"
    ch_query "DROP TABLE \`$DB\`.bls_survey_meta"
    rm -f "$STATE_DIR"/survey-*
    log "done: $(table_rows bls_observations) observations, $(table_rows bls_series) series"
}
