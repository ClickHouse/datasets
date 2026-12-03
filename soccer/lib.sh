# The Pappalardo soccer-logs release: 3.25 million on-the-ball events from 1,941 matches.
#
# Pappalardo, Cintia, Rossi, Massucco, Ferragina, Pedreschi and Giannotti, "A public data set of
# spatio-temporal match events in soccer competitions", Scientific Data 6, 236 (2019).
# https://figshare.com/collections/_/4415000 - CC BY 4.0
#
# This is the only open event-level release of top-flight football that permits commercial use.
# StatsBomb's is larger and better known and its license forbids it; see
# docs/sport-dataset-candidates.md.
#
# Six small files off figshare, 80 MB in total, converting in twenty seconds. Everything is
# replaced on every run; the release is a finished artefact of a paper and has not changed
# since 2019, so the update exists only to notice if it ever does.
#
# The file ids are figshare's, not DOIs, and they are what the API returns for the articles in
# the collection. They are pinned here rather than resolved at run time: a collection can gain
# an article, and a loader that globbed it would quietly change shape.

SOCCER_FILES="${SOCCER_FILES:-14464685:events.zip 14464622:matches.zip 15073721:players.json \
15073697:teams.json 15073685:competitions.json 21385239:tags2name.csv}"
SOCCER_BASE="${SOCCER_BASE:-https://ndownloader.figshare.com/files}"

# soccer_fetch <dir>
soccer_fetch() {
    local dir="$1" pair id name
    mkdir -p "$dir"
    for pair in $SOCCER_FILES; do
        id="${pair%%:*}"; name="${pair##*:}"
        fetch "$SOCCER_BASE/$id" "$dir/$name" || die "could not fetch $name"
    done
    (cd "$dir" && unzip -o -q events.zip && unzip -o -q matches.zip) \
        || die "could not unpack the release"
}

# soccer_load <dir>
soccer_load() {
    local dir="$1" out="$WORK_DIR/tsv" tally="$WORK_DIR/convert.log" events rows
    rm -rf "$out"
    python3 "$DATASET_DIR/convert.py" "$dir" "$out" 2>"$tally" \
        || { rm -rf "$out"; die "the conversion failed: $(tail -2 "$tally")"; }
    events="$(sed -nE 's/.*events=([0-9]+).*/\1/p' "$tally")"
    [ "${events:-0}" -gt 3000000 ] || { rm -rf "$out"; die "only ${events:-0} events; this is not the release this expects"; }
    log "$(cat "$tally")"

    full_load_file soccer_events "$out/events.tsv" TSV --input_format_null_as_default 0
    full_load_file soccer_matches "$out/matches.tsv" TSV --input_format_null_as_default 0
    full_load_file soccer_players "$out/players.tsv" TSV --input_format_null_as_default 0
    full_load_file soccer_teams "$out/teams.tsv" TSV --input_format_null_as_default 0
    full_load_file soccer_competitions "$out/competitions.tsv" TSV --input_format_null_as_default 0
    full_load_file soccer_tags "$out/tags.tsv" TSV --input_format_null_as_default 0
    rm -rf "$out" "$tally"

    rows="$(table_rows soccer_events)"
    [ "$rows" = "$events" ] || die "the converter wrote $events events but $rows rows arrived"
}
