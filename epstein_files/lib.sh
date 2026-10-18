# The DOJ Epstein production, OCR'd, from Hugging Face.
# https://huggingface.co/datasets/svetfm/epstein-fbi-files  -  CC BY 4.0.
#
# The Department of Justice released its Jeffrey Epstein investigative files as Bates-stamped
# scans with no text layer. This loads an OCR of that production: 8,150 documents, 203,034
# pages, 300 million characters, in one 316 MB JSONL file.
#
# WHY NOT THE PRIMARY SOURCES. They were examined first and none of them is loadable:
#
#   FBI Vault (vault.fbi.gov/jeffrey-epstein) - durable .gov URLs and officially redacted, but
#   it is the small 2019 FOIA release, 22 parts of 10 to 44 pages, and the PDFs carry NO text
#   layer at all: pypdf extracts zero characters from all 44 pages of part 1.
#
#   House Oversight Committee's 2025 releases - the largest body of material, 60,000+ pages,
#   but published through Google Drive and Dropbox folders rather than any durable endpoint,
#   as scans. A loader pointed at a Drive folder is not a loader.
#
#   justice.gov/epsteinfiles - 404.
#
# So the OCR has to come from somewhere, and this one is CC BY 4.0, preserves the Bates numbers
# that make a page citable, and carries a per-document confidence score. It is a derived work
# and the .sql says so loudly.
#
# THE REVISION IS PINNED. A Hugging Face dataset is a git repository and `main` moves. Loading
# `main` would mean the table silently changed meaning when the author re-ran their OCR, so the
# commit is named here and recorded in the ledger.

EPSTEIN_REPO="${EPSTEIN_REPO:-svetfm/epstein-fbi-files}"
EPSTEIN_REVISION="${EPSTEIN_REVISION:-0b331d2fba48bebf37fac324df0dd01699de2941}"
EPSTEIN_FILE="${EPSTEIN_FILE:-ocr/all_ocr.jsonl}"

epstein_url() {
    printf 'https://huggingface.co/datasets/%s/resolve/%s/%s' \
        "$EPSTEIN_REPO" "$EPSTEIN_REVISION" "$EPSTEIN_FILE"
}

# epstein_load <jsonl>
epstein_load() {
    local src="$1" tsv="$WORK_DIR/pages.tsv" stats="$WORK_DIR/pages.stats"
    local documents pages empty bytes s rows

    bytes="$(stat -c%s "$src")"
    log "splitting $(numfmt --to=iec "$bytes") of OCR into pages"
    python3 "$DATASET_DIR/convert.py" "$src" "$tsv" 2> "$stats" \
        || { rm -f "$tsv"; die "the conversion failed: $(tail -2 "$stats")"; }
    documents="$(sed -n 's/.*documents=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    pages="$(sed -n 's/.*pages=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    empty="$(sed -n 's/.*empty=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    [ "${documents:-0}" -gt 5000 ] || { rm -f "$tsv"; die "only ${documents:-0} documents found; this is not the corpus this expects"; }
    log "$(printf "%'d" "$documents") documents, $(printf "%'d" "$pages") pages, $(printf "%'d" "$empty") of them blank"

    s="$(create_staging epstein_files)"
    if ! ch_insert_file "$s" "$tsv" TSV --input_format_null_as_default 0; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$tsv"; die "the insert failed"
    fi
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    rm -f "$tsv"
    if [ "${rows:-0}" != "${pages:-0}" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "the converter produced $pages pages but $rows rows were inserted"
    fi
    replace_from_staging epstein_files "$s"

    ch_query "INSERT INTO \`$DB\`.epstein_files_sources
              (repo, revision, file, bytes, documents, pages, rows_loaded, empty_pages, loaded_at)
              VALUES ('$EPSTEIN_REPO', '$EPSTEIN_REVISION', '$EPSTEIN_FILE', $bytes,
                      $documents, $pages, $rows, ${empty:-0}, now())" >/dev/null
    log "epstein_files: $(printf "%'d" "$rows") pages"
}
