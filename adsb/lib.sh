# Loads readsb "trace_full" JSON files (globe history format) into a staging table and appends them
# to planes. This is the incremental path; the initial fill comes from the Cloud service, see
# cloud.sh. Kept in step with the upstream pipeline's loaders (adsblol.sh, adsbe.sh,
# process-file.sh) - the comments below say which of its lessons each part encodes.
TRACE_STRUCT="icao String, r String, t String, dbFlags Int32, noRegData Bool, ownOp String, year UInt16, timestamp Decimal64(3), desc String,
    trace Array(Tuple(Decimal64(3), Float64, Float64, String, Float32, Float32, UInt32, Int32,
        Tuple(alert Int64, alt_geom Int64, gva Int64, nac_p Int64, nac_v Int64, nic Int64, nic_baro Int64, rc Int64, sda Int64, sil Int64, sil_type String, spi Int64,
              track Float64, type String, version Int64, category String, emergency String, flight String, squawk String, baro_rate Int64, nav_altitude_fms Int64,
              nav_altitude_mcp Int64, nav_modes Array(String), nav_qnh Float64, geom_rate Int64, ias Int64, mach Float64, mag_heading Float64, oat Int64, roll Float64,
              tas Int64, tat Int64, true_heading Float64, wd Int64, ws Int64, track_rate Float64, nav_heading Float64),
        LowCardinality(String), Int32, Int32, Int32, Float32))"

# traces_select <file glob> <data_source> [compression]
# Compression is a parameter because the two sources no longer agree: adsb.lol ships the traces
# gzipped inside its tar, while the ADS-B Exchange files are decompressed on download (see below),
# and passing 'gz' for those made every file unreadable.
traces_select() { cat <<SQL
WITH arrayJoin(trace) AS elem, elem.1 AS time_offset, elem.9 AS aircraft
SELECT
    CAST(timestamp + time_offset AS DateTime64(3)) AS time, time::Date AS date,
    icao, r, t, dbFlags, noRegData, ownOp, year, desc,
    elem.2 AS lat, elem.3 AS lon, toInt32OrZero(elem.4) AS altitude, elem.5 AS ground_speed, elem.6 AS track_degrees, elem.7 AS flags, elem.8 AS vertical_rate,
    aircraft.alert, aircraft.alt_geom, aircraft.gva, aircraft.nac_p, aircraft.nac_v, aircraft.nic, aircraft.nic_baro, aircraft.rc, aircraft.sda, aircraft.sil,
    aircraft.sil_type, aircraft.spi, aircraft.track, aircraft.type, aircraft.version, aircraft.category, aircraft.emergency, trimRight(aircraft.flight),
    aircraft.squawk, aircraft.baro_rate, aircraft.nav_altitude_fms, aircraft.nav_altitude_mcp, aircraft.nav_modes, aircraft.nav_qnh, aircraft.geom_rate,
    aircraft.ias, aircraft.mach, aircraft.mag_heading, aircraft.oat, aircraft.roll, aircraft.tas, aircraft.tat, aircraft.true_heading, aircraft.wd, aircraft.ws,
    aircraft.track_rate, aircraft.nav_heading,
    elem.10 AS source, elem.11 AS geometric_altitude, elem.12 AS geometric_vertical_rate, elem.13 AS indicated_airspeed, elem.14 AS roll_angle,
    '$2' AS data_source
FROM file('$1', JSONEachRow, '$TRACE_STRUCT', '${3:-gz}')
SQL
}

# load_traces <glob> <data_source> <label> [compression]: staging -> samples -> append into planes
load_traces() {
    local glob="$1" src="$2" label="$3" comp="${4:-gz}" s
    s="$(create_staging planes)"
    log "$label: parsing traces"
    ch_insert_local "$s" "$(traces_select "$glob" "$src" "$comp")" --engine_file_skip_empty_files 1 --input_format_allow_errors_ratio 0.01 --input_format_allow_errors_num 100000 --max_threads "$(nproc)"
    local n; n="$(table_rows "$s")"
    [ "$n" -gt 0 ] || { warn "$label: no rows parsed"; ch_query "DROP TABLE \`$DB\`.\`$s\`"; return 1; }
    # Topping up a day the table holds part of (topup/run.sh): keep only the rows it lacks.
    if [ -n "${ADSB_TOPUP_DAY:-}" ]; then
        s="$(adsb_only_missing "$s" "$ADSB_TOPUP_DAY" "$n")" || return 1
        n="$(table_rows "$s")"
        [ "$n" -gt 0 ] || { log "$label: nothing was missing"; ch_query "DROP TABLE \`$DB\`.\`$s\`"; return 0; }
    fi
    ch_query "INSERT INTO \`$DB\`.planes_sample10 SELECT * FROM \`$DB\`.\`$s\` WHERE rand() % 10 = 0"
    ch_query "INSERT INTO \`$DB\`.planes_sample100 SELECT * FROM \`$DB\`.\`$s\` WHERE rand() % 100 = 0"
    append_from_staging planes "$s"
    log "$label: $n rows loaded"
}

# adsb_only_missing <staging table> <YYYY-MM-DD> <its rows> -> a second staging table with the rows of
# that day whose (icao, time) is not in adsb_topup_have, which topup/run.sh fills from `planes`.
#
# The check before it returns is the one that matters. If the rows already in the table did not come
# from the archive now being read, nothing would match and the whole day would be stored twice, so
# at least 98% of them have to be found in it.
adsb_only_missing() {
    local s="$1" d="$2" got="$3" have missing out
    out="$(create_staging planes planes_topup_staging)"
    ch_query "INSERT INTO \`$DB\`.\`$out\`
              SELECT s.* FROM \`$DB\`.\`$s\` AS s
              LEFT ANY JOIN (SELECT icao, time, 1 AS here FROM \`$DB\`.adsb_topup_have WHERE date = '$d') AS h
              ON s.icao = h.icao AND s.time = h.time
              WHERE s.date = '$d' AND h.here = 0
              SETTINGS join_algorithm = 'full_sorting_merge', max_threads = 8,
                       max_bytes_before_external_sort = 4000000000" || return 1
    have="$(ch_query "SELECT count() FROM \`$DB\`.adsb_topup_have WHERE date = '$d'")"
    missing="$(table_rows "$out")"
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
    log "adsb.lol $d: the archive has $got rows, the table $have; $missing are missing" >&2
    if [ "$(( (got - missing) * 100 ))" -lt "$(( have * 98 ))" ]; then
        warn "adsb.lol $d: only $(( got - missing )) of the $have rows in the table are in the archive; not adding anything"
        ch_query "DROP TABLE \`$DB\`.\`$out\`"
        return 1
    fi
    echo "$out"
}

# drop_corrupt_traces <directory>
# Upstream archives occasionally contain a corrupted gzip member. One of them used to fail the
# whole day forever, so the file is dropped instead - the cost is a single aircraft's trace.
drop_corrupt_traces() {
    find "$1" -path '*/traces/*' -name '*.json' -print0 2>/dev/null |
        xargs -0 -r -P16 -n200 sh -c 'for f; do gzip -t "$f" 2>/dev/null || { echo "removing corrupted $f" >&2; rm -f "$f"; }; done' _
}

# adsblol_load_day <YYYY-MM-DD>: downloads the daily release from GitHub (split tar parts), mirrors
# it, loads it. Returns 2 if there is nothing to load yet or ever.
#
# A full day is about 3.5 GB. A smaller archive is usually still being uploaded, so it is left for
# the next run - but only for a week. adsb.lol has had outages (2026-05-05 is 236 MB, 2026-05-06
# does not exist at all) and waiting for them to be fixed blocks every later day behind them, so
# after seven days whatever exists is loaded, or the day is given up on.
adsblol_load_day() {
    local d="$1" year name url found=0 old size traces rc=0
    year="$(sql_scalar "toYear(toDate('$d'))")"
    name="v$(sql_scalar "formatDateTime(toDate('$d'), '%Y.%m.%d')")-planes-readsb-prod-0"
    rm -rf "$name" "$name".tar*
    for try_year in "$year" $((year + 1)); do
        for suffix in '' .a{a..z}; do
            url="https://github.com/adsblol/globe_history_${try_year}/releases/download/${name}/${name}.tar${suffix}"
            url_exists "$url" || { [ "$suffix" = '' ] && continue || break; }
            fetch "$url" "${name}.tar${suffix}"
            r2_upload "${name}.tar${suffix}" "$(r2_raw_prefix "adsblol/${name}.tar${suffix}")"
            found=1
        done
        [ "$found" = 0 ] || break
    done
    [ "$found" = 1 ] || return 2
    mkdir -p "$name" && cat "$name".tar* | tar -x -C "$name"
    rm -f "$name".tar*
    drop_corrupt_traces "$name"

    size="$(du -bs "$name" 2>/dev/null | cut -f1)"
    old="$(sql_scalar "toDate('$d') < today() - 7")"
    if [ "${size:-0}" -lt 1000000000 ] && [ "$old" != 1 ]; then
        log "adsb.lol $d is only $(( ${size:-0} / 1000000 )) MB; probably still uploading, will retry"
        rm -rf "$name"; return 2
    fi
    if [ -z "$(find "$name" -path '*/traces/*' -name '*.json' -print -quit 2>/dev/null)" ]; then
        warn "adsb.lol $d has no traces upstream; skipping"
        rm -rf "$name"; return 2
    fi
    # KEEP load_traces' STATUS. `rm -rf` was the last command here, so its exit status became
    # this function's and a day whose traces would not parse looked like a success. The caller
    # then wrote the ledger row that says "loaded", with a row delta of zero, and nothing ever
    # retried the day again - the permanent silent hole this loader was rewritten to avoid.
    # adsb.lol 2026-11-27, -28 and -29 were all recorded that way on the first run after the
    # import; the monitor's "every loaded day in the ledger has rows" is what found it.
    #
    # The traces directory is found rather than spelled out. The pattern here used to expect a
    # directory above it ("*readsb*/traces"), which the tar does not have - it unpacks to
    # ./traces - so file() matched nothing, read zero rows and raised no error. Every day from
    # 2026-11-27, the first one after the Cloud import, was lost that way for five weeks.
    traces="$(find "$name" -type d -name traces -print -quit)"
    load_traces "$traces/**/*.json" adsb.lol "adsb.lol $d" gz || rc=$?
    rm -rf "$name"
    return "$rc"
}

# adsbexchange_load_month <YYYY-MM-01>: the hires-traces sample of the first day of the month.
# Returns 2 if not available.
#
# Driven by the published index.json rather than by recursive wget: the listing is authoritative,
# it gives the exact file count to check completeness against, and crawling the directory tree
# fetched far more than the traces.
adsbexchange_load_month() {
    local m="$1" path base total have round prefix attempt
    path="$(sql_scalar "formatDateTime(toDate('$m'), '%Y/%m/%d')")"
    base="https://samples.adsbexchange.com/hires-traces/$path"
    url_exists "$base/index.json" || return 2
    rm -rf adsbe-work && mkdir -p adsbe-work && cd adsbe-work || return 1

    chl --query "SELECT format('$base/{}/trace_full_{}.json', substring(x, -2), arrayJoin(*) AS x) FROM url('$base/index.json')" > urls.txt || { cd ..; return 2; }
    total="$(wc -l < urls.txt)"
    [ "$total" -gt 0 ] || { warn "adsbexchange $m: empty index"; cd ..; return 2; }

    # The server sends gzip Content-Encoding whether or not it was asked for. Resuming a download
    # splices a plain partial body onto the rest of a gzip one and produces garbage that failed the
    # whole month, so never resume - re-fetch, and let --compression=auto decode.
    for round in 1 2 3; do
        xargs -P8 -n100 wget --no-verbose --no-clobber --compression=auto \
            --tries=10 --waitretry=30 --retry-on-http-error=429,500,502,503,504 < urls.txt 2>&1 |
            grep -v -F -e ' URL:' -e 'already there' || true
        adsbexchange_validate
        have="$(find . -maxdepth 1 -name 'trace_full_*.json' | wc -l)"
        log "adsbexchange $m: round $round, $have of $total files are valid"
        [ "$have" -lt "$total" ] || break
    done

    # A handful of files are permanently broken upstream; a failed download is not the same thing.
    if [ "$((have * 1000))" -lt "$((total * 995))" ]; then
        warn "adsbexchange $m: only $have of $total files; leaving it for the next run"
        cd ..; return 1
    fi

    r2_upload_dir . "$(r2_raw_prefix "adsbexchange/hires-traces/$path")"

    # A month is ~250 GB of JSON. One long insert kept dying, so it goes in batches named by the
    # two-character prefix the files are bucketed under, each retried, each recorded when it lands.
    touch done
    for prefix in $(find . -maxdepth 1 -name 'trace_full_*.json' -printf '%f\n' | cut -c12-13 | sort -u); do
        grep -qxF "$prefix" done && continue
        for attempt in 1 2 3; do
            load_traces "trace_full_${prefix}*.json" adsbexchange "adsbexchange $m [$prefix]" none &&
                { echo "$prefix" >> done; break; }
            warn "adsbexchange $m: batch $prefix failed (attempt $attempt)"
            sleep 60
        done
        grep -qxF "$prefix" done || { warn "adsbexchange $m: giving up on batch $prefix for now"; cd ..; return 1; }
    done
    cd .. && rm -rf adsbe-work
}

# Decompresses anything still raw gzip, parses every newly arrived file, and deletes what does not
# parse so the next round fetches it again. Only files created since the last pass are checked -
# by ctime, because wget sets mtime from the server.
adsbexchange_validate() {
    local f newer=()
    for f in *.json.gz; do
        [ -e "$f" ] || continue
        gzip -dc "$f" > "${f%.gz}.tmp" && mv "${f%.gz}.tmp" "${f%.gz}" && rm -f "$f" || rm -f "$f" "${f%.gz}.tmp"
    done
    [ -e validated ] && newer=(-cnewer validated)
    touch validated.new
    find . -maxdepth 1 -name 'trace_full_*.json' "${newer[@]}" -print0 | xargs -0 -r -P8 -n200 python3 -I -c '
import gzip, json, os, sys
for f in sys.argv[1:]:
    try:
        with open(f, "rb") as fh:
            data = fh.read()
        if data[:2] == b"\x1f\x8b":
            data = gzip.decompress(data)
            with open(f + ".tmp", "wb") as out:
                out.write(data)
            os.replace(f + ".tmp", f)
        json.loads(data)
    except Exception:
        print("removing invalid file", f, flush=True)
        os.remove(f)
' && mv validated.new validated
}

# adsb_seed_ledger
# Records what is already in `planes` so the update loop does not fetch it again.
#
# This is the dangerous moment in the whole design. The update loop reloads any unit the ledger
# does not account for, and reloading a day that is already in the table does not replace it - it
# appends it a second time. So an empty ledger against a full table is not a slow start, it is
# silent duplication of two years of data, and the update refuses to run in that state.
#
# The grouping reads `data_source` and `date` across the whole table. They are an Enum8 and a
# Date, the two narrowest columns there are, so this costs far less than its row count suggests,
# and it is exact - which a sample would not be. A day present in the table but missing from a 1%
# sample would be re-fetched and duplicated, and that is precisely the failure being avoided.
adsb_seed_ledger() {
    local n
    n="$(ch_query "SELECT count() FROM \`$DB\`.adsb_loads FINAL")"
    [ "$n" = 0 ] || { log "adsb_loads already has $n entries; not reseeding"; return 0; }
    log "seeding adsb_loads from the dates present in planes"
    ch_query "INSERT INTO \`$DB\`.adsb_loads (data_source, unit, status, rows_loaded, note)
        SELECT data_source,
               if(data_source = 'adsbexchange', toStartOfMonth(date), date) AS unit,
               'loaded' AS status,
               sum(c) AS rows_loaded,
               'imported from the Cloud service' AS note
        FROM (SELECT data_source, date, count() AS c FROM \`$DB\`.planes GROUP BY data_source, date)
        GROUP BY data_source, unit"
    log "adsb_loads: $(ch_query "SELECT count() FROM \`$DB\`.adsb_loads FINAL") units recorded"
}
