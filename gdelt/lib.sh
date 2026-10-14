# GDELT, the Global Database of Events, Language and Tone: https://www.gdeltproject.org
#
# Everything is plain zipped CSV over HTTP with a published manifest - no API, no key, no cloud
# account. 1.22 million files and about 3.2 TB compressed:
#
#   events    406k files    94 GB   1979-2013 yearly, then daily, then 15-minutely from 2015-02
#   mentions  401k files    70 GB   15-minutely from 2015-02
#   gkg       401k files  2.88 TB   15-minutely from 2015-02  <- the bulk of it
#   gkg_v1     9.8k files   190 GB  daily from 2013-04
#
# A day is the unit of work. For GDELT 2.0 that is 96 fifteen-minute files of one kind, which is
# small enough to redo after an interruption and large enough that 1.2 million files do not become
# 1.2 million inserts. gdelt_files records every file that landed.

GDELT_V2_BASE="${GDELT_V2_BASE:-http://data.gdeltproject.org/gdeltv2}"
GDELT_V1_EVENTS="${GDELT_V1_EVENTS:-http://data.gdeltproject.org/events}"
GDELT_V1_GKG="${GDELT_V1_GKG:-http://data.gdeltproject.org/gkg}"
# Smallest first. events and mentions together are 110 GB and carry most of what people ask of
# GDELT; gkg is 2.88 TB and can grind afterwards.
GDELT_KINDS="${GDELT_KINDS:-events mentions gkg_v1 gkg}"
GDELT_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 1800 -L)

# gdelt_manifest - the master list of every 2.0 file, cached for a day. 128 MB, so it is fetched
# once and reused rather than per unit.
gdelt_manifest() {
    local f="$STATE_DIR/masterfilelist.txt"
    if [ ! -s "$f" ] || [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -gt 86400 ]; then
        "${GDELT_CURL[@]}" "$GDELT_V2_BASE/masterfilelist.txt" -o "$f.tmp" || return 1
        mv "$f.tmp" "$f"
    fi
    echo "$f"
}

# gdelt_units <kind> - every unit of work for this kind, oldest first, as "<version>:<stem>".
#
# A unit is a day for GDELT 2.0 (96 fifteen-minute files) and a single file for 1.0, because 1.0
# is not daily throughout: 27 yearly files cover 1979-2005, 87 monthly files 2006 to early 2013,
# and only then does it go daily. Forcing all of that into "a day" would miss the first 34 years.
#
# The two generations overlap - 1.0 is still published - so events takes 1.0 up to the day 2.0
# begins and 2.0 from there on. They code the same world differently and loading both would double
# every event after 2015-02-18 under two version labels, which is not what a reader wants from one
# table. GDELT_V1_CUTOFF moves the seam if you do want the overlap.
GDELT_V1_CUTOFF="${GDELT_V1_CUTOFF:-20150218}"

gdelt_units() {
    local kind="$1" m pat
    case "$kind" in
        events)
            # 1.0 first: yearly, monthly and daily stems, up to the seam.
            "${GDELT_CURL[@]}" "$GDELT_V1_EVENTS/filesizes" 2>/dev/null | awk -v cut="$GDELT_V1_CUTOFF" '
                $2 ~ /^[0-9]{4}\.zip$/            { print "1.0:" substr($2,1,4); next }
                $2 ~ /^[0-9]{6}\.zip$/            { print "1.0:" substr($2,1,6); next }
                $2 ~ /^[0-9]{8}\.export\.CSV\.zip$/ { if (substr($2,1,8) < cut) print "1.0:" substr($2,1,8) }' | sort -u
            m="$(gdelt_manifest)" || return 1
            awk '$3 ~ /export[.]CSV[.]zip$/ { n=split($3,a,"/"); print "2.0:" substr(a[n],1,8) }' "$m" | sort -u
            ;;
        mentions|gkg)
            m="$(gdelt_manifest)" || return 1
            case "$kind" in mentions) pat="mentions[.]CSV[.]zip$" ;; gkg) pat="gkg[.]csv[.]zip$" ;; esac
            awk -v p="$pat" '$3 ~ p { n=split($3,a,"/"); print "2.0:" substr(a[n],1,8) }' "$m" | sort -u
            ;;
        gkg_v1)
            "${GDELT_CURL[@]}" "$GDELT_V1_GKG/filesizes" 2>/dev/null \
                | awk '$2 ~ /^[0-9]{8}[.]gkg[.]csv[.]zip$/ {print "1.0:" substr($2,1,8)}' | sort -u
            ;;
        *) die "unknown kind: $kind" ;;
    esac
}

# gdelt_urls <kind> <version:stem> - "<compressed bytes><TAB><url>" per file of that unit.
gdelt_urls() {
    local kind="$1" unit="$2" ver="${2%%:*}" stem="${2##*:}" m pat
    if [ "$ver" = "1.0" ]; then
        case "$kind" in
            events)
                # 1979-2005 are <year>.zip, 2006-2013 <yearmonth>.zip, later <day>.export.CSV.zip.
                case ${#stem} in
                    4|6) printf '0\t%s/%s.zip\n' "$GDELT_V1_EVENTS" "$stem" ;;
                    *)   printf '0\t%s/%s.export.CSV.zip\n' "$GDELT_V1_EVENTS" "$stem" ;;
                esac ;;
            gkg_v1) printf '0\t%s/%s.gkg.csv.zip\n' "$GDELT_V1_GKG" "$stem" ;;
        esac
        return 0
    fi
    m="$(gdelt_manifest)" || return 1
    case "$kind" in events) pat="export[.]CSV[.]zip$" ;; mentions) pat="mentions[.]CSV[.]zip$" ;;
                     gkg) pat="gkg[.]csv[.]zip$" ;; esac
    awk -v d="$stem" -v p="$pat" '$3 ~ p { n=split($3,a,"/"); if (substr(a[n],1,8)==d) print $1 "\t" $3 }' "$m"
}

# The positional SELECT for each kind. GDELT ships no headers (except 1.0 GKG), so every source
# column is c1..cN and the cast lives here.
#
# Every output column is aliased to its target name, and that is not cosmetic: ch_insert_local
# moves rows as FORMAT Native, and a Native insert matches columns by *name*, not by position.
# Unaliased expressions arrive called "toUInt64OrZero(c1)", match nothing, and the insert silently
# lands one garbage row instead of 430,941 - which is exactly what happened before these aliases
# existed, with a zero exit status and no warning.
gdelt_select() {
    local kind="$1" glob="$2" ver="${3:-2.0}" i n
    case "$kind" in
      events)
        # 1.0 is 57 columns before 2013-04 and 58 after: SOURCEURL was added partway through and
        # the yearly and monthly bulk files predate it. Declaring 58 and letting the short rows pad
        # (input_format_tsv_allow_variable_number_of_columns) leaves source_url empty for the old
        # files, which is what it honestly is.
        #
        # 1.0 has 57/58 fields and 2.0 has 61: the difference is one *_adm2_code in each of the
        # three geo blocks. Reading 1.0 at 2.0's offsets would shift every geo field by one and
        # put latitudes into country codes, so the geo block offsets differ by generation.
        local g1 g2 g3 da su
        if [ "$ver" = "1.0" ]; then n=58; g1=36; g2=43; g3=50; da=57; su=58
        else                        n=61; g1=36; g2=44; g3=52; da=60; su=61; fi
        local cols=""; for i in $(seq 1 "$n"); do cols="$cols${cols:+, }c$i String"; done
        {
        echo "SELECT '$ver' AS version,"
        echo "    toUInt64OrZero(c1) AS global_event_id,"
        echo "    parseDateTimeBestEffortOrNull(c2)::Nullable(Date) AS day,"
        echo "    toUInt32OrZero(c3) AS month_year, toUInt16OrZero(c4) AS year,"
        echo "    toFloat32OrZero(c5) AS fraction_date,"
        local a i f
        for a in 1 2; do
            i=$(( a == 1 ? 6 : 16 ))
            for f in code name country_code known_group_code ethnic_code religion1_code \
                     religion2_code type1_code type2_code type3_code; do
                echo "    c$i AS actor${a}_${f},"; i=$((i+1))
            done
        done
        echo "    toUInt8OrZero(c26) != 0 AS is_root_event,"
        echo "    c27 AS event_code, c28 AS event_base_code, c29 AS event_root_code,"
        echo "    toUInt8OrZero(c30) AS quad_class, toFloat32OrNull(c31) AS goldstein_scale,"
        echo "    toUInt32OrZero(c32) AS num_mentions, toUInt32OrZero(c33) AS num_sources,"
        echo "    toUInt32OrZero(c34) AS num_articles, toFloat32OrNull(c35) AS avg_tone,"
        local p g
        for p in actor1_geo actor2_geo action_geo; do
            case $p in actor1_geo) g=$g1 ;; actor2_geo) g=$g2 ;; *) g=$g3 ;; esac
            echo "    toUInt8OrZero(c$g) AS ${p}_type, c$((g+1)) AS ${p}_fullname, c$((g+2)) AS ${p}_country_code, c$((g+3)) AS ${p}_adm1_code,"
            if [ "$ver" = "1.0" ]; then
                echo "    '' AS ${p}_adm2_code, toFloat32OrZero(c$((g+4))) AS ${p}_lat, toFloat32OrZero(c$((g+5))) AS ${p}_long, c$((g+6)) AS ${p}_feature_id,"
            else
                echo "    c$((g+4)) AS ${p}_adm2_code, toFloat32OrZero(c$((g+5))) AS ${p}_lat, toFloat32OrZero(c$((g+6))) AS ${p}_long, c$((g+7)) AS ${p}_feature_id,"
            fi
        done
        echo "    parseDateTimeBestEffortOrZero(c$da) AS date_added, c$su AS source_url, now() AS retrieved_at"
        echo "FROM file('$glob', TSV, '$cols')"
        }
        ;;
      mentions)
        local cols=""; for i in $(seq 1 16); do cols="$cols${cols:+, }c$i String"; done
        cat <<SQL
SELECT toUInt64OrZero(c1) AS global_event_id,
    parseDateTimeBestEffortOrZero(c2) AS event_time_date,
    parseDateTimeBestEffortOrZero(c3) AS mention_time_date,
    toUInt8OrZero(c4) AS mention_type, c5 AS mention_source_name, c6 AS mention_identifier,
    toUInt32OrZero(c7) AS sentence_id, toInt32OrZero(c8) AS actor1_char_offset,
    toInt32OrZero(c9) AS actor2_char_offset, toInt32OrZero(c10) AS action_char_offset,
    toUInt8OrZero(c11) != 0 AS in_raw_text, toUInt8OrZero(c12) AS confidence,
    toUInt32OrZero(c13) AS mention_doc_len, toFloat32OrNull(c14) AS mention_doc_tone,
    c15 AS mention_doc_translation_info, c16 AS extras, now() AS retrieved_at
FROM file('$glob', TSV, '$cols')
SQL
        ;;
      gkg)
        local cols=""; for i in $(seq 1 27); do cols="$cols${cols:+, }c$i String"; done
        local names="gkg_record_id date source_collection_identifier source_common_name
            document_identifier v1_counts v21_counts v1_themes v2_enhanced_themes v1_locations
            v2_enhanced_locations v1_persons v2_enhanced_persons v1_organizations
            v2_enhanced_organizations v15_tone v21_enhanced_dates v2_gcam v21_sharing_image
            v21_related_images v21_social_image_embeds v21_social_video_embeds v21_quotations
            v21_all_names v21_amounts v21_translation_info v2_extras_xml"
        {
        echo "SELECT c1 AS gkg_record_id, parseDateTimeBestEffortOrZero(c2) AS date,"
        echo "    toUInt8OrZero(c3) AS source_collection_identifier,"
        i=4
        for nm in $(echo "$names" | tr -s ' \n' ' ' | cut -d' ' -f4-); do
            echo "    c$i AS $nm,"; i=$((i+1))
        done
        echo "    now() AS retrieved_at"
        echo "FROM file('$glob', TSV, '$cols')"
        }
        ;;
      gkg_v1)
        # The only GDELT file with a header row, hence TSVWithNames.
        cat <<SQL
SELECT parseDateTimeBestEffortOrNull(DATE)::Nullable(Date) AS date,
    toUInt32OrZero(NUMARTS) AS num_articles, COUNTS AS counts, THEMES AS themes,
    LOCATIONS AS locations, PERSONS AS persons, ORGANIZATIONS AS organizations, TONE AS tone,
    CAMEOEVENTIDS AS cameo_event_ids, SOURCES AS sources, SOURCEURLS AS source_urls,
    now() AS retrieved_at
FROM file('$glob', TSVWithNames,
    'DATE String, NUMARTS String, COUNTS String, THEMES String, LOCATIONS String, PERSONS String,
     ORGANIZATIONS String, TONE String, CAMEOEVENTIDS String, SOURCES String, SOURCEURLS String')
SQL
        ;;
    esac
}

# gdelt_load_unit <kind> <version:stem>
gdelt_load_unit() {
    local kind="$1" unit="$2" ver="${2%%:*}" stem="${2##*:}" table dir url sz n=0 bytes=0 qid
    case "$kind" in
        events)   table=gdelt_events ;;
        mentions) table=gdelt_mentions ;;
        gkg)      table=gdelt_gkg ;;
        gkg_v1)   table=gdelt_gkg_v1 ;;
    esac
    dir="$WORK_DIR/$kind-$ver-$stem"; rm -rf "$dir"; mkdir -p "$dir"

    while IFS=$'\t' read -r sz url; do
        [ -n "$url" ] || continue
        if "${GDELT_CURL[@]}" "$url" -o "$dir/$(basename "$url")" 2>/dev/null; then
            n=$((n+1)); bytes=$((bytes + ${sz:-0}))
        fi
    done < <(gdelt_urls "$kind" "$unit")
    [ "$n" -gt 0 ] || { rm -rf "$dir"; warn "$kind $unit: nothing downloaded"; return 1; }

    # The zips are read in place. ClickHouse globs inside archives - `*.zip :: *` opens every
    # member of every zip in one statement - so there is no unzip step and no uncompressed scratch.
    #
    # That is not a tidiness point. Extracting first put ~3 GB of GKG on local disk per unit, and
    # at 24 concurrent units iowait went from 4% to 42% with seventeen unzip processes running:
    # the bottleneck moved off the network and onto the local filesystem for no reason at all.
    # A bare `*` inside the archive covers both member spellings, .CSV and .csv.

    qid="gdelt-$kind-$ver-$stem"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$(gdelt_select "$kind" "$dir/*.zip :: *" "$ver")" \
         --input_format_tsv_skip_trailing_empty_lines 1 --input_format_allow_errors_ratio 0.02 \
         --input_format_tsv_allow_variable_number_of_columns 1; then
        warn "$kind $unit: insert failed"; rm -rf "$dir"; return 1
    fi
    ch_query "SYSTEM FLUSH LOGS query_log" >/dev/null 2>&1 || true
    local rows
    rows="$(ch_query "SELECT written_rows FROM system.query_log WHERE query_id='$qid' AND type='QueryFinish' ORDER BY event_time DESC LIMIT 1" 2>/dev/null)"
    ch_query "INSERT INTO \`$DB\`.gdelt_files (kind, version, stem, files, compressed_bytes, rows_loaded)
              VALUES ('$kind', '$ver', '$stem', $n, ${bytes:-0}, ${rows:-0})" >/dev/null 2>&1
    rm -rf "$dir"
    log "$kind $ver:$stem: $n files, $(printf "%'d" "${rows:-0}") rows"
}
