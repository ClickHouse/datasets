# Shared by populate and update. openFDA publishes no changes, only complete exports that it rewrites in
# place, so an endpoint is always loaded whole: download its files, convert each to Native files, check the
# number of records against the manifest, and swap the tables.
source "$DATASET_DIR/tables.sh"
OPENFDA_FILES="$STATE_DIR/files"
OPENFDA_OUT="$STATE_DIR/converted"

# openfda_manifest <endpoint> signature|date|records|files
openfda_manifest() {
    python3 -I -c 'import json, sys
c, n = sys.argv[2].split("/")
x = json.load(open(sys.argv[1]))["results"][c][n]
if sys.argv[3] == "signature": print("%.2f" % sum(float(p["size_mb"]) for p in x["partitions"]), x["total_records"])
elif sys.argv[3] == "date": print(x["export_date"])
elif sys.argv[3] == "records": print(sum(int(p["records"]) for p in x["partitions"]))
else:
    base = f"https://download.open.fda.gov/{sys.argv[2]}/"
    for p in x["partitions"]: print(p["file"][len(base):].replace("/", "-"), p["records"], sep="\t")' \
        "$STATE_DIR/manifest.json" "$1" "$2"
}

# Endpoints that share a table are loaded together, as one group.
openfda_groups() {
    local e
    for e in "${!OPENFDA_TABLES[@]}"; do printf '%s\t%s\n' "${OPENFDA_TABLES[$e]}" "$e"; done \
        | sort | awk -F'\t' '$1 != t { if (t) print g; g = ""; t = $1 } { g = g (g ? " " : "") $2 } END { print g }'
}

# Whether an endpoint has other data than the tables: another size or another number of records. The date of the
# export says nothing, FDA renews it every few days for the same data. The size of an export of many files also
# changes a little with the date, so for these it is another number of records, or a month since the last load.
openfda_pending() {
    local e="$1" now loaded age
    now="$(openfda_manifest "$e" signature)" loaded="$(state_get "loaded.${e/\//_}")"
    [ "${OPENFDA_FORCE:-0}" != 1 ] && [ -n "$loaded" ] || return 0
    [ "$now" != "$loaded" ] || return 1
    case "$e" in drug/event | device/event | device/udi | animalandveterinary/event)
        [ "${now#* }" = "${loaded#* }" ] || return 0
        age=$(( ($(date +%s) - $(stat -c %Y "$STATE_DIR/loaded.${e/\//_}")) / 86400 ))
        [ "$age" -ge 31 ] ;;
    esac
}

# openfda_load <endpoint>...   one group
openfda_load() {
    local e t staged n live expected=0 dir="$OPENFDA_OUT/${1/\//_}" loaded_at failed=0
    local -a tables stagings=()
    read -ra tables <<<"${OPENFDA_TABLES[$1]}"
    mkdir -p "$dir"
    # Conversions of files that are gone, or that are split differently now, must not be loaded.
    for e in "$@"; do openfda_manifest "$e" files | cut -f1 | sed 's/\.json\.zip$//'; done | sort > "$dir/wanted"
    find "$dir" -maxdepth 1 -name '*.ok' -printf '%f\n' | sed 's/\.ok$//' | sort | comm -13 "$dir/wanted" - \
        | while read -r n; do rm -f "$dir/$n".*; done
    for e in "$@"; do
        expected=$((expected + $(openfda_manifest "$e" records)))
        openfda_manifest "$e" files | awk -F'\t' -v e="$e" -v f="$OPENFDA_FILES/$e" -v d="$dir" '{ print e, f "/" $1, $2, d }'
    done > "$dir/jobs"
    xargs -a "$dir/jobs" -P "${OPENFDA_JOBS:-4}" -L1 "$DATASET_DIR/extract.sh" || failed=1
    [ "$failed" = 0 ] || { warn "$*: some files could not be converted; the tables are as they were"; return 1; }

    for t in "${tables[@]}"; do
        # The product data of drugs is the same from file to file.
        local distinct="" main=0
        [ "$t" != openfda_drug_products ] || distinct="LIMIT 1 BY id"
        [ "$t" != "${tables[0]}" ] || main=1
        n="$(ch_local --query "SELECT count() FROM (SELECT * FROM file('$dir/*.$t.native.zst', Native) $distinct)" --max_threads 8)"
        [ "$main" = 0 ] || [ "$t" = openfda_covid_omics ] || [ "$t" = openfda_tobacco_research ] || [ "$n" = "$expected" ] \
            || { warn "$t: $n rows from $expected records"; return 1; }
        live="$(table_rows "$t")"
        [ $((n * 100)) -ge $((live * 95)) ] || [ "${OPENFDA_FORCE:-0}" = 1 ] \
            || { warn "$t: only $n rows in the source, $live in the table; OPENFDA_FORCE=1 loads it anyway"; return 1; }
        staged="$(create_staging "$t")"
        if ! ch_insert_local "$staged" "SELECT * FROM file('$dir/*.$t.native.zst', Native) $distinct" --max_threads 8 \
            || [ "$(table_rows "$staged")" != "$n" ]; then
            warn "$staged does not hold exactly $n rows"
            return 1
        fi
        log "$t: $n rows staged, $live in the table"
    done
    for t in "${tables[@]}"; do replace_from_staging "$t"; done
    loaded_at="$(date +%s)"
    for e in "$@"; do
        openfda_manifest "$e" files | awk -F'\t' -v OFS='\t' -v e="$e" -v l="$loaded_at" -v d="$(openfda_manifest "$e" date)" \
            '{ print e, l, d, $1, $2 }' > "$dir/files.tsv"
        ch_insert_file openfda_files "$dir/files.tsv" TSV
        state_set "loaded.${e/\//_}" "$(openfda_manifest "$e" signature)"
        rm -rf "${OPENFDA_FILES:?}/$e"
    done
    rm -rf "$dir"
    log "$*: loaded, $expected records"
}

openfda_get_manifest() {
    FETCH_FORCE=1 fetch https://api.fda.gov/download.json "$STATE_DIR/manifest.new"
    python3 -I -c 'import json, sys
have = {f"{c}/{n}" for c, v in json.load(open(sys.argv[1]))["results"].items() for n in v}
known = set(sys.argv[2:])
for e in have - known: print("WARNING: new endpoint, not loaded:", e, file=sys.stderr)
sys.exit(f"gone from the manifest: {known - have}" if known - have else 0)' \
        "$STATE_DIR/manifest.new" "${!OPENFDA_TABLES[@]}" || die "the manifest is not as expected"
    mv "$STATE_DIR/manifest.new" "$STATE_DIR/manifest.json"
}

# openfda_run   every group with other data than the tables. One that fails is reported and does not hold up the others.
# OPENFDA_ONLY="food/event drug/ndc" is for tests.
openfda_run() {
    local group e pending attempt failed=0
    local -a groups=() endpoints=()
    mkdir -p "$OPENFDA_FILES" "$OPENFDA_OUT"
    openfda_get_manifest
    while read -r group; do
        pending=0
        for e in $group; do
            [ -z "${OPENFDA_ONLY:-}" ] || [[ " $OPENFDA_ONLY " == *" $e "* ]] || continue
            ! openfda_pending "$e" || pending=1
        done
        [ "$pending" = 0 ] || { groups+=("$group"); endpoints+=($group); }
    done < <(openfda_groups | while read -r group; do
        for e in $group; do openfda_manifest "$e" files; done | wc -l | tr '\n' ' '
        echo "$group"
    done | sort -s -n -k1,1 | cut -d' ' -f2-)
    [ ${#groups[@]} -gt 0 ] || { log "nothing other than what is loaded"; return 0; }
    # The ones with the fewest files first, each as soon as it is there.
    for group in "${groups[@]}"; do
        log "$group: downloading"
        # A run can take a day, and FDA makes some of the exports anew every morning. So each group has a manifest
        # of its own, and another one if the export was replaced in the middle of the download.
        for attempt in 1 2 3; do
            # In the background, because `set -e` is off in anything that `||` or `if` looks at the status of.
            (
                openfda_get_manifest
                # shellcheck disable=SC2086
                python3 -I "$DATASET_DIR/fetch.py" "$STATE_DIR/manifest.json" "$OPENFDA_FILES" 2 $group
                # shellcheck disable=SC2086
                openfda_load $group
            ) &
            ! wait $! || continue 2
            warn "$group: attempt $attempt failed"
        done
        warn "$group: not loaded"
        failed=1
    done
    [ "$failed" = 0 ] || die "some endpoints were not loaded"
}
