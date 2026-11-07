# govinfo: every bill and resolution introduced in the United States Congress since 2003.
#
# https://www.govinfo.gov/bulkdata/BILLSTATUS - the Government Publishing Office's own bulk
# data. Works of the US government; public domain, and govinfo says so in every file.
#
# BILLSTATUS is one XML document a bill, zipped by (congress, bill type): twelve congresses
# times eight types is 96 zips and about 600 MB, which is small for what it contains. The
# full text of the bills is a different collection (BILLS) and is not loaded here; this is
# the record of what was introduced, who signed it, what happened to it and what the
# Congressional Research Service said it did.
#
# A congress stays open for two years and govinfo revises a bill whenever anything happens to
# it, so the current congress is re-fetched on every run and the closed ones are taken from
# the ledger.

GOVINFO_BASE="${GOVINFO_BASE:-https://www.govinfo.gov/bulkdata}"
GOVINFO_UA="${GOVINFO_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

GOVINFO_TYPES="hr s hres sres hjres sjres hconres sconres"

# govinfo_congresses -> every congress BILLSTATUS publishes, oldest first.
govinfo_congresses() {
    curl -fsS --max-time 120 -A "$GOVINFO_UA" -H 'Accept: application/json' \
         "$GOVINFO_BASE/json/BILLSTATUS" \
      | python3 -c "import json,sys;print('\n'.join(sorted(x['name'] for x in json.load(sys.stdin).get('files',[]) if x['name'].isdigit())))"
}

# The congress sitting now. Its records change daily, so it is never taken from the ledger.
govinfo_current() {
    govinfo_congresses | tail -1
}

# tsv-name  table
govinfo_tables() {
    cat <<'LIST'
bills       govinfo_bills
actions     govinfo_bill_actions
sponsors    govinfo_bill_sponsors
subjects    govinfo_bill_subjects
summaries   govinfo_bill_summaries
LIST
}

# govinfo_one <congress> <type> - fetch one zip, parse it, append it, record it.
govinfo_one() {
    local congress="$1" btype="$2"
    local url zip dir out name table n bills current
    current="$(cat "$WORK_DIR/current" 2>/dev/null || echo 0)"
    if [ "$congress" != "$current" ]; then
        n="$(ch_query "SELECT count() FROM \`$DB\`.govinfo_files FINAL WHERE congress = $congress AND bill_type = '$btype'")"
        [ "${n:-0}" -eq 0 ] || return 0
    fi

    url="$GOVINFO_BASE/BILLSTATUS/$congress/$btype/BILLSTATUS-$congress-$btype.zip"
    zip="$WORK_DIR/$congress-$btype.zip"; dir="$WORK_DIR/$congress-$btype"; out="$WORK_DIR/$congress-$btype-tsv"
    curl -fsS --max-time 900 --retry 5 --retry-delay 10 --retry-all-errors \
         -A "$GOVINFO_UA" -o "$zip" "$url" 2>/dev/null \
      || { log "$congress $btype: not published"; rm -f "$zip"; return 0; }
    rm -rf "$dir" "$out"; mkdir -p "$dir" "$out"
    unzip -q -o "$zip" -d "$dir" 2>/dev/null || { rm -rf "$zip" "$dir" "$out"; warn "$congress $btype: bad zip"; return 1; }
    rm -f "$zip"
    python3 "$DATASET_DIR/convert.py" "$dir" "$out" 2>"$out/stats" || { rm -rf "$dir" "$out"; warn "$congress $btype: parse failed"; return 1; }
    rm -rf "$dir"

    while read -r name table; do
        [ -n "$table" ] || continue
        [ -s "$out/$name.tsv" ] || continue
        ch --max_insert_block_size=65536 --query "INSERT INTO \`$DB\`.\`$table\` FORMAT TSV" < "$out/$name.tsv" \
            || { rm -rf "$out"; die "$congress $btype: $table insert failed"; }
    done < <(govinfo_tables)
    bills="$(sed -nE 's/.*bills=([0-9]+).*/\1/p' "$out/stats")"
    rm -rf "$out"
    ch_query "INSERT INTO \`$DB\`.govinfo_files (congress, bill_type, bills) VALUES ($congress, '$btype', ${bills:-0})"
    log "$congress $btype: $(printf "%'d" "${bills:-0}") bills"
}

# govinfo_load - every congress, every bill type.
#
# The current congress is rebuilt rather than appended to: its bills change daily, and with
# no partitions the only way to replace them is to rebuild the tables from every congress.
# That is what GOVINFO_REBUILD does, and the update script uses it.
govinfo_load() {
    local congress btype
    mkdir -p "$WORK_DIR"; govinfo_current > "$WORK_DIR/current"
    while read -r congress; do
        [ -n "$congress" ] || continue
        for btype in $GOVINFO_TYPES; do
            govinfo_one "$congress" "$btype" || true
        done
    done < <(govinfo_congresses)
}

# govinfo_rebuild - drop everything and load it all again. 600 MB, a few minutes.
govinfo_rebuild() {
    local name table
    while read -r name table; do
        [ -n "$table" ] || continue
        ch_query "TRUNCATE TABLE \`$DB\`.\`$table\`"
    done < <(govinfo_tables)
    ch_query "TRUNCATE TABLE \`$DB\`.govinfo_files"
    govinfo_load
}

################################################################################
# The collections beyond BILLSTATUS
#
# govinfo publishes fifteen bulk collections. BILLSTATUS above is the metadata of every bill;
# these three are the texts. They share a ledger (govinfo_units), a politeness setting and a
# shape: a unit is one download, and a unit that is in the ledger is not fetched again.
#
# A load that the source refuses stops the run rather than walking the rest of the queue
# turning every unit into a warning - see docs/completeness-audit.md for what that cost in
# chronicling_america. Ten consecutive failures is the threshold; govinfo is a large federal
# service that does not throttle a single request, so a run of them means something else.
################################################################################

GOVINFO_JOBS="${GOVINFO_JOBS:-4}"
GOVINFO_MAX_FAILS="${GOVINFO_MAX_FAILS:-10}"

govinfo_fail_log()     { printf '%s/consecutive-fails' "$WORK_DIR"; }
govinfo_blocked_mark() { printf '%s/blocked' "$WORK_DIR"; }

govinfo_note_failure() {
    printf 'x\n' >> "$(govinfo_fail_log)"
    local n; n="$(wc -c < "$(govinfo_fail_log)" 2>/dev/null || echo 0)"
    if [ "$n" -ge "$GOVINFO_MAX_FAILS" ]; then
        : > "$(govinfo_blocked_mark)"
        warn "$GOVINFO_MAX_FAILS units failed in a row ($1); stopping the run"
    fi
}

# govinfo_done <collection> <unit> -> 0 if the ledger has it.
govinfo_done() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.govinfo_units FINAL
                   WHERE collection = '$1' AND unit = '$2'")" != 0 ]
}

govinfo_record() {
    ch_query "INSERT INTO \`$DB\`.govinfo_units (collection, unit, rows) VALUES ('$1', '$2', $3)"
}

# govinfo_fetch <url> <out> - curl with the retry policy these loaders share. A 404 is a unit
# that was never published (there is no second session of the current congress yet) and is
# not an error; anything else is.
govinfo_fetch() {
    local url="$1" out="$2" code
    code="$(curl -sS --max-time 1800 --retry 3 --retry-delay 10 \
            --speed-limit 10000 --speed-time 300 -w '%{http_code}' \
            -A "$GOVINFO_UA" -o "$out" "$url" 2>/dev/null)" || code="${code:-000}"
    [ "$code" = "200" ] && return 0
    rm -f "$out"
    [ "$code" = "404" ] && return 2
    warn "$url: HTTP $code"
    return 1
}

# govinfo_insert <table> <tsv> <unit-label> - load a converted file, or die trying. A parse
# that produced nothing is a unit to look at, not a unit to record as done.
govinfo_insert() {
    local table="$1" tsv="$2" label="$3" n
    [ -s "$tsv" ] || { warn "$label: nothing parsed"; return 1; }
    n="$(wc -l < "$tsv")"
    ch --max_insert_block_size=4096 --query \
       "INSERT INTO \`$DB\`.\`$table\` FORMAT TSV" < "$tsv" \
        || { warn "$label: insert failed"; return 1; }
    printf '%s' "$n"
}

################################################################################
# BILLS - the full text of every version of every measure, 113th Congress onward
################################################################################

# govinfo_bills_congresses -> the congresses BILLS publishes. 113 onward; the older text is
# only on govinfo's search API, one document at a time, which is the objection that rules out
# NTRS and UK Discovery in docs/government-archive-candidates.md.
govinfo_bills_congresses() {
    curl -fsS --max-time 120 -A "$GOVINFO_UA" -H 'Accept: application/json' \
         "$GOVINFO_BASE/json/BILLS" \
      | python3 -c "import json,sys;print('\n'.join(sorted(x['name'] for x in json.load(sys.stdin).get('files',[]) if x['name'].isdigit())))" \
      || die "could not list $GOVINFO_BASE/json/BILLS"
}

# govinfo_bills_text_unit <congress> <btype> - both sessions of one bill type.
#
# A unit is a (congress, bill type) and not a (congress, session, bill type), even though
# that is how govinfo files the zips, because a measure reported in one session and acted on
# in the next appears in both - BILLS-118hr1516rh is in the 118th's first session zip and its
# second. Two workers unpacking those zips in parallel each built their skip list before
# either had inserted, and the version went in twice. Unzipping both sessions into one
# directory makes the duplicate a file that overwrites itself, which is what it is.
govinfo_bills_text_unit() {
    local congress="$1" btype="$2"
    local unit="$congress-$btype" session zip dir tsv skip n rc got=0
    [ -e "$(govinfo_blocked_mark)" ] && return 1
    govinfo_done BILLS "$unit" && return 0

    dir="$WORK_DIR/bills-$unit"; tsv="$WORK_DIR/bills-$unit.tsv"
    rm -rf "$dir"; mkdir -p "$dir"
    for session in 1 2; do
        zip="$WORK_DIR/bills-$unit-$session.zip"
        rc=0; govinfo_fetch "$GOVINFO_BASE/BILLS/$congress/$session/$btype/BILLS-$congress-$session-$btype.zip" "$zip" || rc=$?
        # A congress's second session does not exist until it starts.
        [ "$rc" = 2 ] && continue
        [ "$rc" = 0 ] || { rm -rf "$dir"; govinfo_note_failure "BILLS $unit"; return 1; }
        unzip -q -o "$zip" -d "$dir" 2>/dev/null || { rm -f "$zip"; rm -rf "$dir"; warn "BILLS $unit: bad zip"; return 1; }
        rm -f "$zip"
        got=1
    done
    if [ "$got" = 0 ]; then
        rm -rf "$dir"; govinfo_record BILLS "$unit" 0
        return 0
    fi

    # The zip for a session that is still sitting grows as bills are introduced, so an
    # update re-fetches it. A version is an immutable document once published, so the right
    # thing is to append what is new rather than to rewrite the unit.
    skip="$WORK_DIR/bills-$unit.skip"
    ch_query "SELECT package_id FROM \`$DB\`.govinfo_bill_text
              WHERE congress = $congress AND bill_type = '$btype' FORMAT TSV" > "$skip" 2>/dev/null || : > "$skip"
    python3 "$DATASET_DIR/convert_bills.py" "$dir" "$skip" > "$tsv" 2>/dev/null \
        || { rm -rf "$dir" "$tsv" "$skip"; warn "BILLS $unit: parse failed"; return 1; }
    rm -rf "$dir" "$skip"
    if [ ! -s "$tsv" ]; then
        rm -f "$tsv"; govinfo_record BILLS "$unit" 0
        log "BILLS $unit: nothing new"
        return 0
    fi
    n="$(govinfo_insert govinfo_bill_text "$tsv" "BILLS $unit")" || { rm -f "$tsv"; return 1; }
    rm -f "$tsv"
    : > "$(govinfo_fail_log)"
    govinfo_record BILLS "$unit" "$n"
    log "BILLS $unit: $(printf "%'d" "$n") bill version(s)"
}

################################################################################
# FR - the Federal Register, 2000 onward
################################################################################

govinfo_fr_years() {
    curl -fsS --max-time 120 -A "$GOVINFO_UA" -H 'Accept: application/json' \
         "$GOVINFO_BASE/json/FR" \
      | python3 -c "import json,sys;print('\n'.join(sorted(x['name'] for x in json.load(sys.stdin).get('files',[]) if x['name'].isdigit())))" \
      || die "could not list $GOVINFO_BASE/json/FR"
}

govinfo_fr_unit() {
    local year="$1" month="$2"
    local unit="$year-$month" zip dir tsv skip n rc
    [ -e "$(govinfo_blocked_mark)" ] && return 1
    govinfo_done FR "$unit" && return 0

    zip="$WORK_DIR/fr-$unit.zip"; dir="$WORK_DIR/fr-$unit"; tsv="$WORK_DIR/fr-$unit.tsv"
    rc=0; govinfo_fetch "$GOVINFO_BASE/FR/$year/$month/FR-$unit.zip" "$zip" || rc=$?
    # A month in the future, or one the Register has not finished.
    [ "$rc" = 2 ] && return 0
    [ "$rc" = 0 ] || { govinfo_note_failure "FR $unit"; return 1; }

    rm -rf "$dir"; mkdir -p "$dir"
    unzip -q -o "$zip" -d "$dir" 2>/dev/null || { rm -rf "$zip" "$dir"; warn "FR $unit: bad zip"; return 1; }
    rm -f "$zip"
    # The current month's zip grows with every issue. Federal Register documents do not
    # change once printed, so an update appends the new ones and leaves the rest alone.
    skip="$WORK_DIR/fr-$unit.skip"
    ch_query "SELECT if(fr_doc_number != '', fr_doc_number,
                        concat(toString(date), ':', toString(page_start), ':', toString(page_end)))
              FROM \`$DB\`.govinfo_fr_documents
              WHERE toYYYYMM(date) = ${year}${month} FORMAT TSV" > "$skip" 2>/dev/null || : > "$skip"
    python3 "$DATASET_DIR/convert_fr.py" "$dir" "$skip" > "$tsv" 2>/dev/null \
        || { rm -rf "$dir" "$tsv" "$skip"; warn "FR $unit: parse failed"; return 1; }
    rm -rf "$dir" "$skip"
    if [ ! -s "$tsv" ]; then
        rm -f "$tsv"; govinfo_record FR "$unit" 0
        log "FR $unit: nothing new"
        return 0
    fi
    n="$(govinfo_insert govinfo_fr_documents "$tsv" "FR $unit")" || { rm -f "$tsv"; return 1; }
    rm -f "$tsv"
    : > "$(govinfo_fail_log)"
    govinfo_record FR "$unit" "$n"
    log "FR $unit: $(printf "%'d" "$n") document(s)"
}

################################################################################
# STATUTE and PLAW - every enacted law, 1789 onward
################################################################################

govinfo_statute_volumes() {
    curl -fsS --max-time 120 -A "$GOVINFO_UA" -H 'Accept: application/json' \
         "$GOVINFO_BASE/json/STATUTE" \
      | python3 -c "import json,sys;print('\n'.join(str(n) for n in sorted(int(x['name']) for x in json.load(sys.stdin).get('files',[]) if x['name'].isdigit())))" \
      || die "could not list $GOVINFO_BASE/json/STATUTE"
}

govinfo_statute_unit() {
    local vol="$1" xml tsv n rc
    [ -e "$(govinfo_blocked_mark)" ] && return 1
    govinfo_done STATUTE "$vol" && return 0

    xml="$WORK_DIR/statute-$vol.xml"; tsv="$WORK_DIR/statute-$vol.tsv"
    rc=0; govinfo_fetch "$GOVINFO_BASE/STATUTE/$vol/STATUTE-$vol.xml" "$xml" || rc=$?
    [ "$rc" = 2 ] && return 0
    [ "$rc" = 0 ] || { govinfo_note_failure "STATUTE $vol"; return 1; }

    python3 "$DATASET_DIR/convert_uslm.py" STATUTE "$xml" > "$tsv" 2>/dev/null \
        || { rm -f "$xml" "$tsv"; warn "STATUTE $vol: parse failed"; return 1; }
    rm -f "$xml"
    n="$(govinfo_insert govinfo_statutes "$tsv" "STATUTE $vol")" || { rm -f "$tsv"; return 1; }
    rm -f "$tsv"
    : > "$(govinfo_fail_log)"
    govinfo_record STATUTE "$vol" "$n"
    log "STATUTE $vol: $(printf "%'d" "$n") law(s)"
}

# govinfo_plaw_unit <congress> - the slip laws of a congress, minus the ones whose Statutes
# volume is already loaded. PLAW exists to cover the years the bound volumes have not reached
# yet; without the skip list the overlap would be in the table twice.
govinfo_plaw_unit() {
    local congress="$1" zip dir tsv skip n rc kind
    [ -e "$(govinfo_blocked_mark)" ] && return 1
    govinfo_done PLAW "$congress" && return 0

    skip="$WORK_DIR/plaw-$congress.skip"
    # Everything already in the table, not only the STATUTE rows: this is what keeps the
    # overlap with the bound volumes out, and it is also what makes re-running a congress -
    # which the daily update does, because the current one gains laws - a no-op.
    ch_query "SELECT congress, law_type, number FROM \`$DB\`.govinfo_statutes
              WHERE congress = $congress FORMAT TSV" > "$skip" 2>/dev/null || : > "$skip"

    tsv="$WORK_DIR/plaw-$congress.tsv"; : > "$tsv"
    for kind in public private; do
        zip="$WORK_DIR/plaw-$congress-$kind.zip"; dir="$WORK_DIR/plaw-$congress-$kind"
        rc=0; govinfo_fetch "$GOVINFO_BASE/PLAW/$congress/$kind/PLAW-$congress-$kind.zip" "$zip" || rc=$?
        # Not every congress passes a private law, and most recent ones pass none at all.
        [ "$rc" = 2 ] && continue
        [ "$rc" = 0 ] || { rm -f "$skip" "$tsv"; govinfo_note_failure "PLAW $congress $kind"; return 1; }
        rm -rf "$dir"; mkdir -p "$dir"
        unzip -q -o "$zip" -d "$dir" 2>/dev/null || { rm -rf "$zip" "$dir"; warn "PLAW $congress $kind: bad zip"; continue; }
        rm -f "$zip"
        python3 "$DATASET_DIR/convert_uslm.py" PLAW "$dir" "$skip" >> "$tsv" 2>/dev/null \
            || { rm -rf "$dir"; warn "PLAW $congress $kind: parse failed"; }
        rm -rf "$dir"
    done
    rm -f "$skip"

    if [ ! -s "$tsv" ]; then
        # Every law of this congress is already in from its Statutes volume.
        rm -f "$tsv"; govinfo_record PLAW "$congress" 0
        log "PLAW $congress: already covered by the Statutes at Large"
        return 0
    fi
    n="$(govinfo_insert govinfo_statutes "$tsv" "PLAW $congress")" || { rm -f "$tsv"; return 1; }
    rm -f "$tsv"
    : > "$(govinfo_fail_log)"
    govinfo_record PLAW "$congress" "$n"
    log "PLAW $congress: $(printf "%'d" "$n") law(s) not yet in a bound volume"
}

################################################################################
# Driving them
################################################################################

# govinfo_pending <collection> -> the units of a collection, one a line, as worker arguments.
govinfo_pending() {
    local c congress btype year month vol
    case "$1" in
        BILLS)
            while read -r congress; do
                [ -n "$congress" ] || continue
                for btype in $GOVINFO_TYPES; do
                    printf 'BILLS %s %s\n' "$congress" "$btype"
                done
            done < <(govinfo_bills_congresses) ;;
        FR)
            while read -r year; do
                [ -n "$year" ] || continue
                for month in 01 02 03 04 05 06 07 08 09 10 11 12; do
                    printf 'FR %s %s\n' "$year" "$month"
                done
            done < <(govinfo_fr_years) ;;
        STATUTE)
            while read -r vol; do
                [ -n "$vol" ] || continue
                printf 'STATUTE %s\n' "$vol"
            done < <(govinfo_statute_volumes) ;;
        PLAW)
            # One at a time and in order: each congress reads the statutes table to build its
            # skip list, so they must not race each other.
            curl -fsS --max-time 120 -A "$GOVINFO_UA" -H 'Accept: application/json' \
                 "$GOVINFO_BASE/json/PLAW" \
              | python3 -c "import json,sys;print('\n'.join(sorted(x['name'] for x in json.load(sys.stdin).get('files',[]) if x['name'].isdigit())))" \
              | sed 's/^/PLAW /' ;;
    esac
}

# govinfo_backfill <collection> - every pending unit, GOVINFO_JOBS at a time.
govinfo_backfill() {
    local collection="$1" list jobs
    mkdir -p "$WORK_DIR"
    rm -f "$(govinfo_blocked_mark)" "$(govinfo_fail_log)"
    list="$WORK_DIR/pending-$collection.txt"
    govinfo_pending "$collection" > "$list"
    [ -s "$list" ] || die "$collection: no units to load - the bulk index did not answer"
    # A random few, for a smoke test. Never a default; see docs/completeness-audit.md.
    if [ "${GOVINFO_LIMIT:-0}" -gt 0 ]; then
        shuf -n "$GOVINFO_LIMIT" "$list" > "$list.cut"; mv "$list.cut" "$list"
    fi
    jobs="$GOVINFO_JOBS"
    [ "$collection" = PLAW ] && jobs=1
    log "$collection: $(grep -c . "$list") unit(s), $jobs at a time"
    export DATASETS_NO_LOCK=1
    xargs -P "$jobs" -L1 "$DATASET_DIR/populate/run.sh" --unit < "$list" || true
    if [ -e "$(govinfo_blocked_mark)" ]; then
        rm -f "$(govinfo_blocked_mark)" "$(govinfo_fail_log)"
        die "$collection: govinfo stopped serving us part-way. What is loaded is recorded;
     re-run to continue from govinfo_units."
    fi
    rm -f "$(govinfo_fail_log)"
}

# govinfo_unit <collection> <args...> - the worker.
govinfo_unit() {
    local c="$1"; shift
    case "$c" in
        BILLS)   govinfo_bills_text_unit "$@" ;;
        FR)      govinfo_fr_unit "$@" ;;
        STATUTE) govinfo_statute_unit "$@" ;;
        PLAW)    govinfo_plaw_unit "$@" ;;
        *)       die "unknown collection: $c" ;;
    esac
}
