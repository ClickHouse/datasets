# MusicBrainz: the open music encyclopaedia, published twice a week as a full database export.
# https://musicbrainz.org/doc/MusicBrainz_Database/Download
#
# The export is PostgreSQL COPY output - one headerless TSV per table, columns in the order
# CreateTables.sql declares them, `\N` for NULL and backslash escapes for tabs and newlines. That is
# exactly ClickHouse's TabSeparated, so each table is a straight stream into a table of the same shape;
# musicbrainz/generate-tables.py keeps the shapes in step with upstream.
MB_BASE="https://data.metabrainz.org/pub/musicbrainz/data/fullexport"

# The table lists come from musicbrainz/tables.sh, which generate-tables.py writes alongside the table
# definitions. They used to be written out here as well, and `track` - the largest table in the export -
# was in one list and not the other, so it silently never loaded.
source "$DATASET_DIR/tables.sh"

# MUSICBRAINZ_TABLES restricts a run to the named tables, which is what to reach for when one of them
# needs reloading on its own.
if [ -n "${MUSICBRAINZ_TABLES:-}" ]; then
    read -r -a mb_wanted <<<"$MUSICBRAINZ_TABLES"
    mb_filter() {
        local t keep=()
        for t in "$@"; do
            if [[ " ${mb_wanted[*]} " == *" $t "* ]]; then keep+=("$t"); fi
        done
        echo "${keep[@]:-}"
    }
    read -r -a MB_CORE_TABLES <<<"$(mb_filter "${MB_CORE_TABLES[@]}")"
    read -r -a MB_DERIVED_TABLES <<<"$(mb_filter "${MB_DERIVED_TABLES[@]}")"
fi

# mb_latest: the timestamped directory of the newest full export, e.g. 20260905-002519.
mb_latest() { curl -fsSL --max-time 120 "$MB_BASE/LATEST" | tr -d '[:space:]'; }

# mb_fetch_and_extract <export> <archive> <table...>: one decompression pass for all the members we
# want. bzip2 at 7.5 GB is the slowest part of the load, so it runs through lbzip2 across all cores.
mb_fetch_and_extract() {
    local export="$1" archive="$2"; shift 2
    local url="$MB_BASE/$export/$archive" t missing=0
    for t in "$@"; do [ -s "mbdump/$t" ] || missing=1; done
    if [ "$missing" = 0 ]; then log "already extracted: $archive"; return 0; fi
    log "extracting ${#@} tables from $archive"
    # Not mirrored to raw/. MusicBrainz publishes a new export twice a week, so a mirror of each one
    # would add 8 GB to the bucket every few days to preserve something that was already superseded.
    fetch "$url" "$archive"
    local members=()
    for t in "$@"; do members+=("mbdump/$t"); done
    tar -I lbzip2 -xf "$archive" -C . "${members[@]}"
    rm -f "$archive"
}

# mb_load <table>: mbdump/<table> into datasets.musicbrainz_<table>, checking first that the file has
# as many columns as the table does. A schema change upstream that adds a column would otherwise load
# silently and shift every value after it.
mb_load() {
    local t="$1" target="musicbrainz_$1" f="mbdump/$1" want have
    [ -s "$f" ] || die "$f is missing from the export"
    want="$(ch_query "SELECT count() FROM system.columns WHERE database = '$DB' AND table = '$target'")"
    # Straight from the file, not `head | head`: the reader exiting after one line sends SIGPIPE to
    # the writer, and under `set -o pipefail` that is exit 141 for the whole script.
    have="$(awk -F'\t' 'NR == 1 { print NF; exit }' "$f")"
    [ "$want" = "$have" ] || die "$target has $want columns but $f has $have; rerun musicbrainz/generate-tables.py"
    full_load_file "$target" "$f" TabSeparated --input_format_null_as_default 0
    log "$target: $(table_rows "$target") rows"
    rm -f "$f"
}

# mb_load_export <export>: the whole thing.
mb_load_export() {
    local export="$1" t
    cd "$WORK_DIR"
    if [ ${#MB_CORE_TABLES[@]} -gt 0 ]; then
        mb_fetch_and_extract "$export" mbdump.tar.bz2 "${MB_CORE_TABLES[@]}"
        for t in "${MB_CORE_TABLES[@]}"; do mb_load "$t"; done
    fi
    if [ ${#MB_DERIVED_TABLES[@]} -gt 0 ]; then
        mb_fetch_and_extract "$export" mbdump-derived.tar.bz2 "${MB_DERIVED_TABLES[@]}"
        for t in "${MB_DERIVED_TABLES[@]}"; do mb_load "$t"; done
    fi
    rmdir mbdump 2>/dev/null || true
}
