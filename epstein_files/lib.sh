# The DOJ Epstein production, OCR'd, from Hugging Face.
# https://huggingface.co/datasets/svetfm/epstein-fbi-files  -  CC BY 4.0.
#
# The Department of Justice released its Jeffrey Epstein investigative files as Bates-stamped
# scans with no text layer. This loads an OCR of that production: 8,150 documents, 203,034
# pages, 300 million characters, in one 316 MB JSONL file.
#
# Why not the primary sources. They were examined first and none of them is loadable:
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
# The revision is pinned. A Hugging Face dataset is a git repository and `main` moves. Loading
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

# The House Oversight Committee's release of 12 November 2025 (epstein_files_house_oversight):
# one CSV of (filename, text), 25,800 files. The original upload, tensonaut/EPSTEIN_FILES_20K, has
# been withdrawn from Hugging Face; this is a verbatim re-upload of it, pinned. Checked 2026-12-03:
# the same 25,800 rows, by sum(cityHash64(filename, text)), as default.epstein on the AI_CH_* service.
EPSTEIN_HO_REPO="${EPSTEIN_HO_REPO:-teyler/epstein-files-20k}"
EPSTEIN_HO_REVISION="${EPSTEIN_HO_REVISION:-1e669c107a8351eed3f28e99e727249d40b393ea}"
EPSTEIN_HO_FILE="${EPSTEIN_HO_FILE:-EPS_FILES_20K_NOV2025.txt}"
EPSTEIN_HO_ROWS="${EPSTEIN_HO_ROWS:-25800}"

epstein_ho_url() {
    printf 'https://huggingface.co/datasets/%s/resolve/%s/%s' \
        "$EPSTEIN_HO_REPO" "$EPSTEIN_HO_REVISION" "$EPSTEIN_HO_FILE"
}

epstein_ho_load() {
    local src="$1" bytes s rows bad empty docs
    bytes="$(stat -c%s "$src")"
    s="$(create_staging epstein_files_house_oversight)"
    # Every filename is '<IMAGES|TEXT>-<volume>-HOUSE_OVERSIGHT_<n>.txt'; one that is not makes
    # extract() return '' or 0, and the check below fails the load.
    ch --query "INSERT INTO \`$DB\`.\`$s\` (bates_number, source, volume, filename, text)
                SELECT extract(filename, 'HOUSE_OVERSIGHT_[0-9]+'), extract(filename, '^(IMAGES|TEXT)-'),
                       toUInt8OrZero(extract(filename, '^[A-Z]+-([0-9]{3})-')), filename, text
                FROM input('filename String, text String') FORMAT CSVWithNames" < "$src" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the House Oversight insert failed"; }
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    bad="$(ch_query "SELECT countIf(bates_number = '' OR source = '' OR volume = 0) + (count() - uniqExact(bates_number, source)) FROM \`$DB\`.\`$s\`")"
    empty="$(ch_query "SELECT countIf(text = '') FROM \`$DB\`.\`$s\`")"
    docs="$(ch_query "SELECT uniqExact(bates_number) FROM \`$DB\`.\`$s\`")"
    if [ "$rows" != "$EPSTEIN_HO_ROWS" ] || [ "$bad" != 0 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "House Oversight: $rows rows (expected $EPSTEIN_HO_ROWS), $bad with an unparsed filename or a repeated (stamp, folder)"
    fi
    replace_from_staging epstein_files_house_oversight "$s"
    ch_query "INSERT INTO \`$DB\`.epstein_files_sources
              (repo, revision, file, bytes, documents, pages, rows_loaded, empty_pages, loaded_at)
              VALUES ('$EPSTEIN_HO_REPO', '$EPSTEIN_HO_REVISION', '$EPSTEIN_HO_FILE', $bytes,
                      $docs, $rows, $rows, $empty, now())" >/dev/null
    log "epstein_files_house_oversight: $(printf "%'d" "$rows") files, $(printf "%'d" "$docs") documents"
}
