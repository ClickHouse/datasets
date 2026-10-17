# The Online Encyclopedia of Integer Sequences. https://oeis.org/
#
# Neil Sloane began collecting integer sequences on punched cards in 1964; the OEIS now holds
# 400,379 of them and is the reference work of its field. CC BY-SA 4.0, and the OEIS Foundation
# publishes a complete git export of the database, regenerated daily.
#
# THE SOURCE IS THE GIT EXPORT, NOT stripped.gz. OEIS publishes two convenient bulk files -
# stripped.gz with the terms and names.gz with the names - and neither carries the OFFSET, which
# is the index of a sequence's first term. Without it the only honest index column is "position
# in the published list", which is not n: A000040 is 1-indexed because there is no zeroth prime,
# A000004 starts at 0, and a few sequences start negative. The git export has the %O line, so it
# is what this reads - one 207 MB tarball against two smaller ones, for a column that is right.
#
# B-FILES ARE NOT LOADED. Many entries have a b-file extending them to thousands of terms, and
# the export references them but keeps their contents in Git LFS, excluded from a clone by
# default and running to many gigabytes on the OEIS Foundation's own server. Fetching 400,000 of
# them individually is not something to do to a volunteer-funded project. What is here is the
# terms the entry itself publishes: 44.5 per sequence on average.

OEIS_TARBALL="${OEIS_TARBALL:-https://codeload.github.com/oeis/oeisdata/tar.gz/refs/heads/main}"

# oeis_load - fetch, convert and replace all three tables.
oeis_load() {
    local tar="$WORK_DIR/oeisdata.tar.gz" prefix="$WORK_DIR/oeis"
    FETCH_FORCE=1 fetch "$OEIS_TARBALL" "$tar" || die "the OEIS export could not be downloaded"
    log "$(numfmt --to=iec "$(stat -c %s "$tar")") of git export"

    local stats="$WORK_DIR/convert.stats"
    rm -f "$prefix".*.tsv
    if ! python3 "$DATASET_DIR/convert.py" "$tar" "$prefix" 2> "$stats"; then
        warn "the converter failed: $(tail -3 "$stats" | tr '\n' ' ')"
        rm -f "$tar" "$prefix".*.tsv "$stats"; die "conversion failed"
    fi
    rm -f "$tar"
    log "$(tr '\n' ' ' < "$stats")"

    # Anchored at the start of a line: the converter prints one key per line precisely so that
    # `terms=` cannot be matched inside `sequences_without_terms=`.
    local n_seq n_terms n_big
    n_seq="$(sed -n 's/^sequences=//p' "$stats")"
    n_terms="$(sed -n 's/^terms=//p' "$stats")"
    n_big="$(sed -n 's/^too_big_for_int256=//p' "$stats")"
    rm -f "$stats"

    # The encyclopedia does not shrink. A conversion that produced a fraction of what it should
    # have is a parse that stopped understanding the format, and replacing the tables with it
    # would be worse than leaving yesterday's in place.
    [ "${n_seq:-0}" -gt 300000 ]  || die "only ${n_seq:-0} sequences parsed; not replacing the tables"
    [ "${n_terms:-0}" -gt 10000000 ] || die "only ${n_terms:-0} terms parsed; not replacing the tables"

    # NULL for a term too large for an Int256 is written as \N, which is the TSV convention and
    # has to be enabled explicitly or it arrives as the two-character string.
    full_load_file oeis "$prefix.terms.tsv" TSV --input_format_null_as_default 0
    full_load_file oeis_sequences "$prefix.sequences.tsv" TSV
    full_load_file oeis_keywords "$prefix.keywords.tsv" TSV
    rm -f "$prefix".*.tsv
    log "$(printf "%'d" "${n_terms:-0}") terms, of which $(printf "%'d" "${n_big:-0}") do not fit an Int256"
}
