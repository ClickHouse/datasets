# The Crystallography Open Database (https://www.crystallography.net/cod/): every CIF file in the
# COD tree, parsed into cod_structures with the file itself kept whole.
#
# The only current bulk route is the rsync daemon - rsync://www.crystallography.net/cif/, which
# COD documents for mirroring. The HTTP archives (www.crystallography.net/archives/: cod.zip,
# cod-cifs-mysql.{zip,tgz,txz}) were last rebuilt on 2025-02-09 (LAST_RELEASE.txt: SVN revision
# 297631) and miss everything since, so they are not used. The tree is 535,257 CIF files and
# 118.4 GB (measured 2026-11-29 with `rsync -r --list-only`): the median file is 13 kB, and the
# mean is 220 kB because a few thousand recent files embed their raw reflection data
# (_shelx_hkl_file / _iucr_refine_fcf_details), up to 62 MB each.
#
# Unit of work: a second-level directory of the tree, `D/DD` - up to 10,000 consecutive COD ids
# (1/00 is 1000000-1009999), 73 of them. A unit is rsynced into $COD_DIR/u/, parsed by
# parse_cif.py straight into a staging table under a query id that is a function of the unit
# and the build, counted, recorded in the ledger ($COD_DIR/done/), and deleted locally - so the
# disk never holds more than COD_JOBS units (the largest is 4.2 GB). Merges on the staging table
# stay stopped until the swap, so drop_parts_of undoes a unit whose insert died; a unit with
# rows in staging and no ledger file is undone and loaded again on resume.
#
# Updates are incremental by file. The listing gives every file's size and mtime; the table holds
# the same two, so a file that is new or changed is fetched alone (rsync --files-from), and the
# staging table is the current table minus the changed and vanished files plus the re-parsed
# ones - a server-side copy, not 118 GB from Vilnius. Above COD_FULL_THRESHOLD changed files it
# rebuilds from scratch instead.
#
# Politeness: COD's rsync daemon is a single server at Vilnius University. COD_JOBS (default 2)
# rsyncs at once. An rsync that fails to start (the daemon refusing - "max connections",
# "auth failed") raises a marker that stops every worker, and the run dies. COD's HTTPS port
# reset our connections intermittently on 2026-11-29 (plain HTTP answered); nothing here uses it.
#
# License: CC0. "All data in the COD and the database itself are dedicated to the public domain
# and licensed under the CC0 License. Users of the data should acknowledge the original authors
# of the structural data." (https://www.crystallography.net/cod/)

COD_RSYNC="${COD_RSYNC:-rsync://www.crystallography.net/cif}"
COD_JOBS="${COD_JOBS:-2}"
COD_FULL_THRESHOLD="${COD_FULL_THRESHOLD:-50000}"
# How many files a unit may differ by between the listing and its own rsync a few minutes later
# (COD commits to the tree continuously), and how many the whole table may differ from the listing.
COD_UNIT_TOLERANCE="${COD_UNIT_TOLERANCE:-20}"
COD_TOTAL_TOLERANCE="${COD_TOTAL_TOLERANCE:-200}"
# Smoke tests only: COD_UNITS='1/00 9/01' loads those units (and refuses to swap over more rows).
COD_UNITS="${COD_UNITS:-}"

COD_STAGING=cod_structures_staging
# Outside the action's WORK_DIR, so that a build populate started is resumed by update and the
# other way round (they share a lock).
COD_DIR="$STATE_DIR/build"
mkdir -p "$COD_DIR"

cod_rsync() {
    # --contimeout: the daemon not answering at all; --timeout: a transfer that stalls.
    TZ=UTC rsync --contimeout=120 --timeout=900 "$@"
}

# cod_listing <out.tsv> - path, size, mtime (epoch) of every CIF in the tree.
cod_listing() {
    local out="$1" n
    # TZ=UTC: --list-only prints mtimes in the local zone.
    cod_rsync -r --list-only "$COD_RSYNC/" > "$out.raw" || die "the COD rsync listing failed"
    awk '$1 ~ /^-/ && $5 ~ /^[0-9]\/[0-9][0-9]\/[0-9][0-9]\/[0-9]+\.cif$/ {
            gsub(",", "", $2); gsub("/", "-", $3)
            print $5 "\t" $2 "\t" $3 " " $4
         }' "$out.raw" > "$out.tmp"
    # Dates to epoch seconds in one pass.
    ch_local --query "SELECT path, size, toUnixTimestamp(toDateTime(t, 'UTC'))
                      FROM file('$out.tmp', TSV, 'path String, size UInt64, t String')
                      FORMAT TSV" > "$out"
    rm -f "$out.raw" "$out.tmp"
    n="$(wc -l < "$out")"
    # 535,257 on 2026-11-29. A refused or truncated listing must not look like a small COD.
    [ "$n" -ge 500000 ] || die "the COD listing has $n CIF files; expected over 500,000"
    if [ -n "$COD_UNITS" ]; then
        # Smoke tests: the listing is cut to the chosen directories, so that an update against
        # a table holding only those sees no difference beyond real changes.
        awk -F'\t' -v units="$COD_UNITS" 'BEGIN {split(units, a, " "); for (i in a) keep[a[i] "/"] = 1}
                                          (substr($1, 1, 5) in keep)' "$out" > "$out.tmp"
        mv "$out.tmp" "$out"
        n="$(wc -l < "$out")"
    fi
    log "COD listing: $n CIF files"
}

cod_select() {
    cat <<'SQL'
SELECT
    toUInt32(cod_id) AS cod_id,
    file,
    toUInt64(size) AS file_size,
    toDateTime(toUInt32(mtime), 'UTC') AS file_mtime,
    toUInt32OrNull(revision) AS svn_revision,
    parseDateTimeBestEffortOrNull(svn_date, 'UTC') AS svn_date,
    toUInt8(blocks) AS data_blocks,
    cod_database_code,
    toUInt32OrNull(duplicate) AS duplicate_of,
    toUInt32OrNull(fobs) AS fobs_code,
    arrayFilter(x -> x != '', splitByChar('\x1e', authors_s)) AS authors,
    title, journal,
    toUInt16OrNull(year_s) AS year,
    volume, issue, page_first, page_last, doi,
    formula_sum, formula_moiety,
    toFloat64OrNull(weight) AS formula_weight,
    arrayFilter(x -> x != '', splitByChar('\x1e', elements_s)) AS elements,
    toUInt8(length(elements)) AS n_elements,
    mineral, name_systematic, name_common,
    toFloat64OrNull(a_s) AS a, toFloat64OrNull(b_s) AS b, toFloat64OrNull(c_s) AS c,
    toFloat64OrNull(alpha_s) AS alpha, toFloat64OrNull(beta_s) AS beta, toFloat64OrNull(gamma_s) AS gamma,
    toFloat64OrNull(volume_s) AS cell_volume,
    toUInt16OrNull(z_s) AS z,
    hm AS space_group_hm, hall AS space_group_hall,
    toUInt16OrNull(sg_s) AS space_group_number,
    lower(system_s) AS crystal_system,
    toFloat64OrNull(temp_s) AS temperature,
    toFloat64OrNull(pressure_s) AS pressure,
    radiation AS radiation_type,
    toFloat64OrNull(wavelength_s) AS wavelength,
    toFloat64OrNull(r_s) AS r_factor,
    toFloat64OrNull(wr_s) AS wr_factor,
    toFloat64OrNull(gof_s) AS goodness_of_fit,
    toFloat64OrNull(density_s) AS density,
    toUInt32(sites) AS n_atom_sites,
    cif
FROM table
SQL
}
COD_STRUCTURE='cod_id String, file String, size String, mtime String, revision String, svn_date String, blocks String, cod_database_code String, duplicate String, fobs String, authors_s String, title String, journal String, year_s String, volume String, issue String, page_first String, page_last String, doi String, formula_sum String, formula_moiety String, weight String, elements_s String, mineral String, name_systematic String, name_common String, a_s String, b_s String, c_s String, alpha_s String, beta_s String, gamma_s String, volume_s String, z_s String, hm String, hall String, sg_s String, system_s String, temp_s String, pressure_s String, radiation String, wavelength_s String, r_s String, wr_s String, gof_s String, density_s String, sites String, cif String'

# Every output name of cod_select must be a column of the table, and the other way round: a Native
# insert drops an unknown name in silence.
cod_check_columns() {
    local want got
    want="$(grep -oE '^    [a-z_]+ ' "$DATASET_DIR/cod_structures.sql" | awk '{print $1}' | sort)"
    got="$(ch_local --input-format TabSeparated --structure "$COD_STRUCTURE" \
               --query "DESCRIBE ($(cod_select))" < /dev/null | cut -f1 | sort)"
    [ -n "$got" ] && [ "$want" = "$got" ] \
        || die "cod_select and cod_structures.sql disagree: $(diff <(echo "$want") <(echo "$got") | grep '^[<>]' | tr '\n' ' ')"
}

# cod_parse_insert <root> <file list> <staging> <query id> -> prints the rows inserted
cod_parse_insert() {
    local root="$1" list="$2" s="$3" qid="$4" parsed n
    python3 -I "$DATASET_DIR/parse_cif.py" "$root" < "$list" 2> "$list.parse.log" \
        | INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(cod_select)" --input-format TabSeparated --structure "$COD_STRUCTURE" \
        || { warn "parse/insert failed for $list: $(tail -3 "$list.parse.log" | tr '\n' ' ')"; return 1; }
    parsed="$(grep -oE '^parsed [0-9]+ files$' "$list.parse.log" | awk '{print $2}')"
    n="$(inserted_rows "$qid")"
    [ -n "$parsed" ] && [ "$n" = "$parsed" ] || { warn "$list: parsed ${parsed:-?} files, inserted $n rows"; return 1; }
    echo "$n"
}

# cod_unit <build> <unit, e.g. 1/00> - one directory of the tree into staging. Runs in a worker.
cod_unit() {
    local build="$1" unit="$2" tag dir list listed got n qid rc
    [ ! -e "$COD_DIR/blocked" ] || return 0
    tag="${unit//\//-}"
    [ ! -e "$COD_DIR/done/$tag" ] || return 0
    qid="cod-$build-$tag"
    drop_parts_of "$COD_STAGING" "$qid"
    dir="$COD_DIR/u/$tag"
    mkdir -p "$dir/$unit"
    rc=0
    cod_rsync -rt --delete "$COD_RSYNC/$unit/" "$dir/$unit/" 2> "$dir.rsync.log" || rc=$?
    if [ "$rc" = 5 ] || [ "$rc" = 10 ] || grep -qE '@ERROR|max connections' "$dir.rsync.log"; then
        touch "$COD_DIR/blocked"
        warn "$unit: the COD rsync daemon refused us (exit $rc): $(head -2 "$dir.rsync.log" | tr '\n' ' ')"
        return 1
    elif [ "$rc" != 0 ] && [ "$rc" != 24 ]; then
        # 24 is "some files vanished before they could be transferred": a file COD removed
        # mid-run, which the count check below allows for.
        warn "$unit: rsync failed (exit $rc): $(tail -2 "$dir.rsync.log" | tr '\n' ' ')"
        return 1
    fi
    list="$dir.files"
    (cd "$dir" && find "$unit" -type f -name '*.cif' | sort) > "$list"
    got="$(wc -l < "$list")"
    listed="$(awk -F'\t' -v u="$unit/" 'index($1, u) == 1' "$COD_DIR/listing.tsv" | wc -l)"
    if [ $((got - listed)) -gt "$COD_UNIT_TOLERANCE" ] || [ $((listed - got)) -gt "$COD_UNIT_TOLERANCE" ]; then
        warn "$unit: rsync brought $got CIF files, the listing has $listed"
        return 1
    fi
    n="$(cod_parse_insert "$dir" "$list" "$COD_STAGING" "$qid")" || { drop_parts_of "$COD_STAGING" "$qid"; return 1; }
    mkdir -p "$COD_DIR/done"
    printf '%s\t%s\t%s\n' "$unit" "$n" "$listed" > "$COD_DIR/done/$tag"
    rm -rf "$dir" "$dir.files" "$dir.files.parse.log" "$dir.rsync.log"
    log "$unit: $n structures"
}

# The full build: every unit into a fresh (or resumed) staging table, then one swap.
cod_build_full() {
    local build units=() u missing=0 expected staged listed
    cod_check_columns
    if [ "${COD_FRESH:-0}" = 1 ] || ! table_exists "$COD_STAGING" || [ ! -s "$COD_DIR/build" ]; then
        rm -rf "$COD_DIR/done" "$COD_DIR/u" "$COD_DIR/build"
        create_staging cod_structures "$COD_STAGING" >/dev/null
        date -u +%Y%m%d%H%M%S > "$COD_DIR/build"
    fi
    build="$(cat "$COD_DIR/build")"
    rm -f "$COD_DIR/blocked"
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$COD_STAGING\`"
    [ -s "$COD_DIR/listing.tsv" ] || cod_listing "$COD_DIR/listing.tsv"
    if [ -n "$COD_UNITS" ]; then
        read -ra units <<<"$COD_UNITS"
    else
        mapfile -t units < <(cut -f1 "$COD_DIR/listing.tsv" | cut -c1-4 | sort -u)
    fi
    # 73 on 2026-11-29: 1/00-1/56, 2/00-2/31, 4/00-4/35, 7/00-7/25, 8/00-8/10, 9/00-9/02 and a few more.
    [ -n "$COD_UNITS" ] || [ "${#units[@]}" -ge 60 ] || die "only ${#units[@]} directories in the listing"
    log "build $build: ${#units[@]} directories into $COD_STAGING"

    printf '%s\n' "${units[@]}" \
        | DATASETS_NO_LOCK=1 xargs -P "$COD_JOBS" -I{} "$DATASET_DIR/populate/run.sh" --unit "$build" {} || true
    [ ! -e "$COD_DIR/blocked" ] || die "the COD rsync daemon refused us; the build is kept, rerun to resume"
    for u in "${units[@]}"; do
        [ -e "$COD_DIR/done/${u//\//-}" ] || missing=$((missing + 1))
    done
    [ "$missing" = 0 ] || die "$missing directories failed; the build is kept, rerun to resume"

    expected="$(cat "$COD_DIR"/done/* | awk -F'\t' '{s += $2} END {print s + 0}')"
    staged="$(table_rows "$COD_STAGING")"
    [ "$staged" = "$expected" ] || die "staging holds $staged rows, the directories inserted $expected"
    if [ -z "$COD_UNITS" ]; then
        listed="$(wc -l < "$COD_DIR/listing.tsv")"
        [ $((staged - listed)) -le "$COD_TOTAL_TOLERANCE" ] && [ $((listed - staged)) -le "$COD_TOTAL_TOLERANCE" ] \
            || die "staged $staged structures, the listing has $listed"
    else
        local live
        live="$(table_rows cod_structures)"
        [ "$live" -le "$staged" ] || die "smoke-test build ($staged rows) would replace $live rows; not swapping"
    fi
    cod_check_staging
    replace_from_staging cod_structures "$COD_STAGING"
    rm -rf "$COD_DIR/done" "$COD_DIR/u" "$COD_DIR/build" "$COD_DIR/listing.tsv"
    log "done: $staged structures"
}

cod_check_staging() {
    [ "$(ch_query "SELECT count() = uniqExact(cod_id) FROM \`$DB\`.\`$COD_STAGING\`")" = 1 ] \
        || die "duplicate COD ids in staging"
    # Parser sanity: nearly every COD file has a cell and a formula. A tokenizer bug shows here
    # first. Measured on the first units: well under 1% miss either.
    [ "$(ch_query "SELECT countIf(a IS NULL OR formula_sum = '') <= 0.02 * count() FROM \`$DB\`.\`$COD_STAGING\`")" = 1 ] \
        || die "more than 2% of the staged structures have no cell or no formula; the parser is wrong"
}

# The weekly update: fetch only what changed since the table was built.
cod_update() {
    local changes n_changed n_removed s live listed staged qid
    table_exists cod_structures && [ "$(table_rows cod_structures)" -gt 0 ] || die "cod_structures is empty; run populate"
    if table_exists "$COD_STAGING" && [ -s "$COD_DIR/build" ]; then
        log "a full build is in progress; resuming it"
        cod_build_full
        return
    fi
    cod_check_columns
    rm -rf "$COD_DIR/inc"; mkdir -p "$COD_DIR/inc"
    cod_listing "$COD_DIR/inc/listing.tsv"
    ch_query "SELECT file, file_size, toUnixTimestamp(file_mtime) FROM \`$DB\`.cod_structures FORMAT TSV" \
        > "$COD_DIR/inc/table.tsv"
    # changed: in the listing and not in the table with the same size and mtime.
    # removed: in the table and not in the listing.
    awk -F'\t' 'FILENAME == ARGV[1] {t[$1] = $2 "\t" $3; next}
                {seen[$1] = 1; if (t[$1] != $2 "\t" $3) print $1 > "/dev/stdout"}
                END {for (f in t) if (!(f in seen)) print f > "/dev/stderr"}' \
        "$COD_DIR/inc/table.tsv" "$COD_DIR/inc/listing.tsv" \
        > "$COD_DIR/inc/changed.txt" 2> "$COD_DIR/inc/removed.txt"
    n_changed="$(wc -l < "$COD_DIR/inc/changed.txt")"
    n_removed="$(wc -l < "$COD_DIR/inc/removed.txt")"
    log "$n_changed new or changed files, $n_removed removed"
    if [ "$n_changed" = 0 ] && [ "$n_removed" = 0 ]; then
        log "nothing to do"
        return 0
    fi
    if [ "$n_changed" -gt "$COD_FULL_THRESHOLD" ]; then
        log "over $COD_FULL_THRESHOLD changed files: rebuilding in full"
        mv "$COD_DIR/inc/listing.tsv" "$COD_DIR/listing.tsv"
        cod_build_full
        return
    fi

    local rc=0
    if [ "$n_changed" -gt 0 ]; then
        mkdir -p "$COD_DIR/inc/files"
        cod_rsync -rt --files-from="$COD_DIR/inc/changed.txt" "$COD_RSYNC/" "$COD_DIR/inc/files/" \
            2> "$COD_DIR/inc/rsync.log" || rc=$?
        [ "$rc" = 0 ] || [ "$rc" = 23 ] || [ "$rc" = 24 ] \
            || die "rsync of the changed files failed (exit $rc): $(tail -2 "$COD_DIR/inc/rsync.log" | tr '\n' ' ')"
    fi
    (cd "$COD_DIR/inc/files" 2>/dev/null && find . -type f -name '*.cif' | sed 's|^\./||' | sort) > "$COD_DIR/inc/fetched.txt" || true

    s="$(create_staging cod_structures cod_structures_inc)"
    # Everything the table has that neither changed nor vanished, copied server-side.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.cod_changes"
    ch_query "CREATE TABLE \`$DB\`.cod_changes (file String) ENGINE = MergeTree ORDER BY file SETTINGS disk = '$(dataset_disk)'"
    cat "$COD_DIR/inc/changed.txt" "$COD_DIR/inc/removed.txt" > "$COD_DIR/inc/drop.txt"
    ch_insert_file cod_changes "$COD_DIR/inc/drop.txt" TSV
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT * FROM \`$DB\`.cod_structures
              WHERE file NOT IN (SELECT file FROM \`$DB\`.cod_changes)"
    ch_query "DROP TABLE \`$DB\`.cod_changes"
    if [ -s "$COD_DIR/inc/fetched.txt" ]; then
        qid="cod-inc-$(date -u +%Y%m%d%H%M%S)"
        cod_parse_insert "$COD_DIR/inc/files" "$COD_DIR/inc/fetched.txt" "$s" "$qid" >/dev/null \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the changed files did not load"; }
    fi
    listed="$(wc -l < "$COD_DIR/inc/listing.tsv")"
    staged="$(table_rows "$s")"
    [ $((staged - listed)) -le "$COD_TOTAL_TOLERANCE" ] && [ $((listed - staged)) -le "$COD_TOTAL_TOLERANCE" ] \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "staged $staged structures, the listing has $listed"; }
    COD_STAGING="$s" cod_check_staging
    replace_from_staging cod_structures "$s"
    log "done: $staged structures ($(wc -l < "$COD_DIR/inc/fetched.txt") re-parsed, $n_removed removed)"
    rm -rf "$COD_DIR/inc"
}
