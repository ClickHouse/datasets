# The Protein Data Bank: entries and chain sequences from wwPDB's derived data,
# https://files.wwpdb.org/pub/pdb/derived_data/ - rebuilt weekly (Fridays/Saturdays).
#
#   index/entries.idx     ~58 MB, one line per entry: id, header, date, compound, source, authors,
#                         resolution, method (tab-separated, two header lines)
#   pdb_entry_type.txt    ~5 MB, id, prot/nuc/prot-nuc, diffraction/EM/NMR/other
#   pdb_seqres.txt.gz     ~69 MB, FASTA of every chain: >101m_A mol:protein length:154  MYOGLOBIN
#
# Dates in entries.idx are MM/DD/YY: parsed with that format, because best-effort parsing read
# 12/05/94 as the 12th of May. Licence: CC0 1.0 (wwPDB data usage policy: "the PDB archive ... available under the CC0 1.0
# Universal Public Domain Dedication"). Both tables are replaced on each load.

source "$REPO_ROOT/lib/bio/tools.sh"

PDB_BASE="${PDB_BASE:-https://files.wwpdb.org/pub/pdb/derived_data}"

pdb_run() {
    local s n src_n f2t
    curl -fsS -A "$BIO_UA" "$PDB_BASE/pdb_entry_type.txt" -o "$WORK_DIR/types.tsv" || die "no pdb_entry_type.txt"
    curl -fsS -A "$BIO_UA" "$PDB_BASE/index/entries.idx" -o "$WORK_DIR/entries.idx" || die "no entries.idx"
    [ "$(head -1 "$WORK_DIR/entries.idx")" = 'IDCODE, HEADER, ACCESSION DATE, COMPOUND, SOURCE, AUTHOR LIST, RESOLUTION, EXPERIMENT TYPE (IF NOT X-RAY)' ] \
        || die "entries.idx has a new header"
    # Without its two header lines, so that no skip-lines setting reaches the joined types file.
    tail -n +3 "$WORK_DIR/entries.idx" > "$WORK_DIR/entries.tsv"
    src_n="$(grep -c . "$WORK_DIR/entries.tsv")"
    s="$(create_staging pdb_entries)"
    ch_insert_local "$s" "
        SELECT
            upper(e.id) AS pdb_id, e.header AS header,
            toDate32(ifNull(parseDateTimeOrNull(e.date, '%m/%d/%y'), toDateTime(0))) AS deposited,
            e.compound AS compound, e.source AS source,
            arrayMap(x -> trimBoth(x), extractAll(e.authors, '([^,]+, (?:[A-Z][A-Za-z-]*\\\\.)+)')) AS authors,
            toFloat32OrNull(e.resolution) AS resolution,
            if(e.method = '', 'X-RAY DIFFRACTION', e.method) AS method,
            t.type AS entry_type, t.class AS method_class
        FROM file('$WORK_DIR/entries.tsv', TSVRaw, 'id String, header String, date String, compound String, source String, authors String, resolution String, method String') AS e
        LEFT JOIN file('$WORK_DIR/types.tsv', TSVRaw, 'id String, type String, class String') AS t ON lower(t.id) = lower(e.id)" \
        || die "the entries load failed"
    n="$(table_rows "$s")"
    [ "$n" = "$src_n" ] || die "pdb_entries: staged $n of $src_n entries"
    replace_from_staging pdb_entries "$s"
    log "pdb_entries: $n entries"

    f2t="$(bio_tool fasta2tsv)"
    s="$(create_staging pdb_chains)"
    curl -fsS -A "$BIO_UA" "$PDB_BASE/pdb_seqres.txt.gz" | pigz -dc | "$f2t" 2> "$WORK_DIR/f2t.log" \
        | ch_insert_local "$s" "
            SELECT
                upper(splitByChar('_', id)[1]) AS pdb_id,
                substring(id, position(id, '_') + 1) AS chain,
                extract(hdr, '^mol:(\\\\S+)') AS molecule_type,
                toUInt32OrZero(extract(hdr, 'length:(\\\\d+)')) AS length,
                trimBoth(extract(hdr, 'length:\\\\d+\\\\s+(.*)\$')) AS description,
                MD5(seq) AS sequence_md5,
                seq AS sequence
            FROM table" --input-format TSV --structure 'id String, hdr String, seq String' \
        || die "the chains load failed"
    rec="$(grep -oE '^fasta2tsv: [0-9]+ records' "$WORK_DIR/f2t.log" | awk '{print $2}')"
    n="$(table_rows "$s")"
    [ -n "$rec" ] && [ "$n" = "$rec" ] || die "pdb_chains: staged $n of ${rec:-?} chains"
    replace_from_staging pdb_chains "$s"
    log "done: $n chains"
}
