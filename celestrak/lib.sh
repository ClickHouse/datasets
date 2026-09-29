# CelesTrak (https://celestrak.org), Dr T.S. Kelso's republication of the US Space Force's public
# catalog of objects in Earth orbit.
#
# Their usage policy is specific and they enforce it with a firewall, so this loader obeys it to the
# letter: GP data is fetched at most once every two hours, the SATCAT at most twice a day, and any
# response that is not HTTP 200 stops the run rather than being retried. A 301 or 404 means the URL
# is wrong, a 50x means the server is struggling, and in both cases the policy says to stop and tell
# a human. See https://celestrak.org/usage-policy.php.
#
# The TLE format is dead here. CelesTrak ran out of five-digit catalog numbers on 2026-07-11 and new
# objects are numbered from 100000, which a TLE line cannot hold. Everything below reads the JSON
# (OMM) form instead, which has no such limit and no Y2K-era two-digit year either.

CELESTRAK_BASE="https://celestrak.org"
CELESTRAK_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"
# The GP groups worth keeping apart. `active` is everything with current elements; the rest overlap
# with it and are recorded so a reader can ask "which of these were in the Starlink list that day"
# without having to know the constellation's catalog ranges.
CELESTRAK_GROUPS="${CELESTRAK_GROUPS:-active}"

# How long a downloaded file is considered current, in seconds. CelesTrak recomputes GP data every
# two hours and asks that nobody fetch the same data twice inside one of its update windows; they
# enforce it on the bigger lists with a 403. So the window is part of the fetch, not just part of
# the cron schedule - re-running populate by hand must not cost CelesTrak a second download.
CELESTRAK_MIN_AGE="${CELESTRAK_MIN_AGE:-7200}"

# celestrak_get <path with query> <destination>
# The whole of the usage policy, in one function: reuse what we already have, identify ourselves,
# accept only 200, and stop on anything else. `curl -f` is not enough - it would let a 301 to the
# legacy domain through quietly.
celestrak_get() {
    local url="$CELESTRAK_BASE/$1" dest="$2" code age
    if [ -s "$dest" ]; then
        age=$(( $(date +%s) - $(stat -c %Y "$dest") ))
        if [ "$age" -lt "$CELESTRAK_MIN_AGE" ]; then
            log "$(basename "$dest") was fetched ${age}s ago; reusing it rather than asking again"
            return 0
        fi
    fi
    code="$(curl -sS --max-time 600 -A "$CELESTRAK_UA" -o "$dest" -w '%{http_code}' "$url" || echo 000)"
    case "$code" in
        200) return 0 ;;
        301|302) die "$url returned HTTP $code - the URL is legacy or wrong-domain; fix it, do not retry (usage policy)" ;;
        403) die "$url returned 403 - we are over a limit or already firewalled; stop and check with CelesTrak" ;;
        404) die "$url returned 404 - this query is outdated; fix it rather than retrying (usage policy)" ;;
        5*)  die "$url returned $code - the server is struggling and the policy says to stop immediately" ;;
        *)   die "$url returned HTTP $code" ;;
    esac
}

# celestrak_load_gp <table>
# Appends the current element sets. ReplacingMergeTree on (norad_cat_id, epoch) means re-running
# inside one update window costs a duplicate that the next merge removes, rather than a wrong count.
celestrak_load_gp() {
    cd "$WORK_DIR"
    local t="$1" g f n
    for g in $CELESTRAK_GROUPS; do
        f="gp-$g.json"
        celestrak_get "NORAD/elements/gp.php?GROUP=$g&FORMAT=json" "$f"
        # An empty array is what CelesTrak returns for an unknown group, and it is not an error to
        # them; it is to us, because it would silently record nothing.
        n="$(python3 -c "import json;print(len(json.load(open('$f'))))" 2>/dev/null || echo 0)"
        [ "$n" -gt 0 ] || die "group '$g' returned $n records"
        ch_insert_local "$t" "
            SELECT
                toUInt32(NORAD_CAT_ID) AS norad_cat_id,
                parseDateTime64BestEffort(EPOCH, 6) AS epoch,
                OBJECT_NAME AS object_name,
                OBJECT_ID AS object_id,
                MEAN_MOTION AS mean_motion,
                ECCENTRICITY AS eccentricity,
                INCLINATION AS inclination,
                RA_OF_ASC_NODE AS ra_of_asc_node,
                ARG_OF_PERICENTER AS arg_of_pericenter,
                MEAN_ANOMALY AS mean_anomaly,
                toUInt8(EPHEMERIS_TYPE) AS ephemeris_type,
                CLASSIFICATION_TYPE AS classification_type,
                toUInt16(ELEMENT_SET_NO) AS element_set_no,
                toUInt32(REV_AT_EPOCH) AS rev_at_epoch,
                BSTAR AS bstar,
                MEAN_MOTION_DOT AS mean_motion_dot,
                MEAN_MOTION_DDOT AS mean_motion_ddot,
                '$g' AS source,
                now() AS retrieved_at
            FROM file('$f', JSONEachRow,
                'OBJECT_NAME String, OBJECT_ID String, EPOCH String, MEAN_MOTION Float64,
                 ECCENTRICITY Float64, INCLINATION Float64, RA_OF_ASC_NODE Float64,
                 ARG_OF_PERICENTER Float64, MEAN_ANOMALY Float64, EPHEMERIS_TYPE Int32,
                 CLASSIFICATION_TYPE String, NORAD_CAT_ID Int64, ELEMENT_SET_NO Int32,
                 REV_AT_EPOCH Int64, BSTAR Float64, MEAN_MOTION_DOT Float64,
                 MEAN_MOTION_DDOT Float64')"
        log "$g: $n element sets"
    done
}

# celestrak_load_satcat <table>
# Replaced rather than appended: rows change as objects decay and statuses are corrected, and at
# 70,000 rows the whole thing is cheaper to reload than to reconcile.
celestrak_load_satcat() {
    cd "$WORK_DIR"
    local t="$1" f=satcat.csv s
    celestrak_get "pub/satcat.csv" "$f"
    s="$(create_staging "$t")"
    # Dates are empty for objects still in orbit and for a handful with no recorded launch date;
    # toDate32OrNull would make them 1970, which would read as a launch in 1970.
    ch_insert_local "$s" "
        SELECT
            toUInt32(NORAD_CAT_ID) AS norad_cat_id,
            OBJECT_NAME AS object_name, OBJECT_ID AS object_id,
            OBJECT_TYPE AS object_type, OPS_STATUS_CODE AS ops_status_code, OWNER AS owner,
            toDate32OrDefault(LAUNCH_DATE, toDate32('1970-01-01')) AS launch_date,
            LAUNCH_SITE AS launch_site,
            toDate32OrDefault(DECAY_DATE, toDate32('1970-01-01')) AS decay_date,
            toFloat32OrZero(PERIOD) AS period, toFloat32OrZero(INCLINATION) AS inclination,
            toInt32OrZero(APOGEE) AS apogee, toInt32OrZero(PERIGEE) AS perigee,
            toFloat32OrZero(RCS) AS rcs,
            DATA_STATUS_CODE AS data_status_code, ORBIT_CENTER AS orbit_center, ORBIT_TYPE AS orbit_type,
            now() AS retrieved_at
        FROM file('$f', CSVWithNames,
            'OBJECT_NAME String, OBJECT_ID String, NORAD_CAT_ID Int64, OBJECT_TYPE String,
             OPS_STATUS_CODE String, OWNER String, LAUNCH_DATE String, LAUNCH_SITE String,
             DECAY_DATE String, PERIOD String, INCLINATION String, APOGEE String, PERIGEE String,
             RCS String, DATA_STATUS_CODE String, ORBIT_CENTER String, ORBIT_TYPE String')"
    replace_from_staging "$t" "$s"
    log "satcat: $(table_rows "$t") objects"
}
