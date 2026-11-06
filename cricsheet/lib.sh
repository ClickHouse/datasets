# Cricsheet: ball-by-ball data for 23,216 cricket matches, transcribed by volunteers since 2009.
#
# https://cricsheet.org - the data is Open Data Commons Attribution, the XML form CC BY 4.0.
#
# One zip of 23,241 JSON files, 149 MB down and 4 GB unpacked, which converts in well under a
# minute. There is no incremental form and no need for one: the whole archive is replaced on
# every run, which is also how a corrected scorecard - and they correct them - reaches us.
#
# The match id is the file name. Cricsheet numbers its files from its own database and that
# number is the only identifier a match has; nothing inside the JSON names it.

CRICSHEET_URL="${CRICSHEET_URL:-https://cricsheet.org/downloads/all_json.zip}"

# cricsheet_load <zip>
cricsheet_load() {
    local zip="$1" m="$WORK_DIR/matches.tsv" d="$WORK_DIR/deliveries.tsv"
    local tally="$WORK_DIR/convert.log" matches deliveries rows

    log "converting"
    python3 "$DATASET_DIR/convert.py" "$zip" "$m" "$d" 2>"$tally" \
        || { rm -f "$m" "$d"; die "the conversion failed: $(tail -2 "$tally")"; }
    read -r matches deliveries <<<"$(sed -nE 's/.*matches=([0-9]+) deliveries=([0-9]+).*/\1 \2/p' "$tally" | tail -1)"
    [ "${matches:-0}" -gt 20000 ] || { rm -f "$m" "$d"; die "only ${matches:-0} matches; this is not the archive this expects"; }
    log "$(printf "%'d" "$matches") matches, $(printf "%'d" "$deliveries") deliveries"

    full_load_file cricsheet_matches "$m" TSV --input_format_null_as_default 0 \
        || die "the match insert failed"
    full_load_file cricsheet_deliveries "$d" TSV --input_format_null_as_default 0 \
        || die "the delivery insert failed"
    rm -f "$m" "$d" "$tally"

    rows="$(table_rows cricsheet_deliveries)"
    [ "$rows" = "$deliveries" ] || die "the converter wrote $deliveries deliveries but $rows rows arrived"
}
