# The Federal Reserve Board's Data Download Program: eighteen statistical releases.
#
# https://www.federalreserve.gov/datadownload/ - one zip per release, SDMX-ML inside, no key and
# no registration. 81 MB of zips holding 1.2 GB of XML, 15 million observations. The whole thing
# downloads in under a minute, which is why it is reloaded whole on every run.
#
# This is the other half of the open replacement for FRED. Where [`bls`](../bls/) has the labour
# and price statistics, this has the rates, the monetary aggregates, industrial production and
# the financial accounts - everything FRED labels "Board of Governors of the Federal Reserve
# System".
#
# ## It is being retired, and the files say so
#
# Every data file the DDP serves carries this in its header, and it is quoted here in full
# because it dates this loader:
#
#   "The Data Download Program (DDP) application is being retired. During the week of November 9,
#    the 'Build Your Package' feature in the Data Download Program (DDP) will be removed in
#    preparation for the eventual retirement of the DDP. For complete release data, please refer
#    to data release pages. For customized data retrieval, please use the tools available through
#    Federal Reserve Economic Data (FRED)."
#
# The feature being removed is the one that builds a custom package from a series picker. The
# whole-release endpoint this loader uses - Output.aspx?rel=<REL>&filetype=zip, with no series
# parameter - still answers, and is what the Board points at when it says "complete release
# data". When it stops answering the monitor will say so within a day, and the replacement is the
# per-release CSV on each release's own page.
#
# Note what the retirement notice recommends instead: FRED. Whose terms of use forbid
# redistributing what it holds. The statistics themselves are public domain either way, and this
# takes them from the Board.

FRB_BASE="${FRB_BASE:-https://www.federalreserve.gov/datadownload/Output.aspx}"
FRB_UA="${FRB_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
FRB_PAUSE="${FRB_PAUSE:-2}"            # between releases; eighteen requests, no hurry
FRB_RELEASES="${FRB_RELEASES:-}"       # restrict, for development

# The releases, in the order the Board lists them on the download page. There is no machine
# index of these - the page is the index - so they are here, and the monitor checks that every
# one still returns a zip.
FRB_ALL="CHGDEL CP DSR E2 FOR G17 G19 G20 H10 H15 H3 H41 H6 H8 PRATES SCOOS SLOOS Z1"

frb_releases_list() { printf '%s\n' ${FRB_RELEASES:-$FRB_ALL}; }

# frb_fetch <release> -> path to the zip
#
# The response is generated per request rather than served from a file, so there is no
# Last-Modified to be conditional on and nothing to resume; it is a megabyte or two at a time and
# the whole set is a minute.
frb_fetch() {
    local r="$1" p="$WORK_DIR/$1.zip"
    curl -fsSL --max-time 900 --retry 5 --retry-delay 10 --retry-all-errors -A "$FRB_UA" \
         -o "$p.tmp" "$FRB_BASE?rel=$r&filetype=zip" || die "$r: could not download"
    # An error page is HTML and would otherwise sit in the working directory looking like a zip.
    unzip -l "$p.tmp" >/dev/null 2>&1 || { rm -f "$p.tmp"; die "$r: the download is not a zip"; }
    mv "$p.tmp" "$p"
    sleep "$FRB_PAUSE"
    printf '%s\n' "$p"
}

# frb_header <zip> <release> <field> -> one field of the SDMX message header
#
# `|| true` because the pipeline is deliberately short-circuited: `head` closes the pipe after a
# few kilobytes and `unzip` dies of SIGPIPE, which with `set -o pipefail` is a failed command and
# with `set -e` is the end of the run. Reading 620 MB of Z.1 to the end to find a line that is in
# the first twenty is the alternative.
frb_header() {
    { unzip -p "$1" "$2_data.xml" 2>/dev/null | head -c 8000 \
      | sed -n "s|.*<message:$3>\(.*\)</message:$3>.*|\1|p" | head -1; } || true
}

# frb_load_release <release> <obs staging> <series staging> <codes staging>
frb_load_release() {
    local r="$1" obs="$2" ser="$3" cod="$4" zip name prepared n_obs n_ser bytes
    zip="$(frb_fetch "$r")"
    bytes="$(stat -c %s "$zip")"
    name="$(frb_header "$zip" "$r" Name)"
    prepared="$(frb_header "$zip" "$r" Prepared)"

    python3 "$DATASET_DIR/convert.py" "$zip" "$r" observations \
      | ch --query "INSERT INTO \`$DB\`.\`$obs\` (release, series, date, value, status) FORMAT TSV" \
      || die "$r: the observations did not load"

    python3 "$DATASET_DIR/convert.py" "$zip" "$r" series > "$WORK_DIR/$r.series.tsv"
    ch_insert_local "$ser" "$(sed -e "s|__FILE__|$WORK_DIR/$r.series.tsv|g" \
                              "$DATASET_DIR/extract/series.sql")" \
      || die "$r: the series did not load"

    python3 "$DATASET_DIR/convert.py" "$zip" "$r" codes \
      | ch --query "INSERT INTO \`$DB\`.\`$cod\` (release, codelist, listname, code, description) FORMAT TSV" \
      || die "$r: the code lists did not load"

    n_obs="$(ch_query "SELECT count() FROM \`$DB\`.\`$obs\` WHERE release = '$r'")"
    n_ser="$(ch_query "SELECT count() FROM \`$DB\`.\`$ser\` WHERE release = '$r'")"
    [ "${n_obs:-0}" -gt 0 ] || die "$r: no observations"
    ch_query "INSERT INTO \`$DB\`.frb_releases (release, name, prepared, series, observations, first, last, bytes)
              SELECT '$r', '$(sed "s/'/''/g" <<<"$name")',
                     parseDateTimeBestEffortOrZero('$prepared'),
                     $n_ser, count(), min(date), max(date), $bytes
              FROM \`$DB\`.\`$obs\` WHERE release = '$r'"
    log "$r: $(printf "%'d" "$n_obs") observations of $(printf "%'d" "$n_ser") series - $name"
    rm -f "$zip" "$WORK_DIR/$r.series.tsv"
}

frb_run() {
    local r obs ser cod
    create_tables
    obs="$(create_staging frb_observations)"
    ser="$(create_staging frb_series)"
    cod="$(create_staging frb_codes)"
    for r in $(frb_releases_list); do
        frb_load_release "$r" "$obs" "$ser" "$cod"
    done
    replace_from_staging frb_observations "$obs"
    replace_from_staging frb_series "$ser"
    replace_from_staging frb_codes "$cod"
    log "done: $(table_rows frb_observations) observations, $(table_rows frb_series) series"
}
