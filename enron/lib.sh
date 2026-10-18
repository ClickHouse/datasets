# The Enron email corpus, as Carnegie Mellon distributes it.
# https://www.cs.cmu.edu/~enron/
#
# One 423 MB tarball holding 517,401 message files in maildir layout, frozen since 2015. Public
# domain by way of the Federal Energy Regulatory Commission, which made the mailboxes public
# during its investigation into Enron's collapse.
#
# ONE UNIT OF WORK, because the corpus is one file and has not changed in a decade. The table is
# replaced whole; there is nothing incremental to do and no ledger of parts, only a record of
# what the single load contained.
#
# THE ARRAYS GO IN AS LITERALS. convert.py emits `['a@b','c@d']` for the address columns and the
# TSV reader parses those as Array(String) directly, which is why the escaping in convert.py has
# to handle both TSV and ClickHouse string quoting.

ENRON_URL="${ENRON_URL:-https://www.cs.cmu.edu/~enron/enron_mail_20150507.tar.gz}"

# enron_load <tar.gz>
enron_load() {
    local tar="$1" tsv="$WORK_DIR/enron.tsv" stats="$WORK_DIR/enron.stats"
    local files failures bytes s rows

    bytes="$(stat -c%s "$tar")"
    log "parsing $(numfmt --to=iec "$bytes") of maildir"
    python3 "$DATASET_DIR/convert.py" "$tar" "$tsv" 2> "$stats" || { rm -f "$tsv"; die "the conversion failed: $(tail -2 "$stats")"; }
    files="$(sed -n 's/.*files=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    failures="$(sed -n 's/.*failures=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    [ "${files:-0}" -gt 400000 ] || { rm -f "$tsv"; die "only ${files:-0} message files found in the archive; it is not the corpus this expects"; }
    log "$(printf "%'d" "$files") message files, $(printf "%'d" "${failures:-0}") unparseable"

    s="$(create_staging enron_emails)"
    if ! ch_insert_file "$s" "$tsv" TSV --input_format_null_as_default 0 --query_id "enron-$(date -u +%s)"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$tsv"; die "the insert failed"
    fi
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    rm -f "$tsv"

    # Every file that parsed became a row. The gap is exactly the failures, and if it is not,
    # the TSV lost rows somewhere between the converter and the table.
    if [ "$(( files - ${failures:-0} ))" != "${rows:-0}" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$files files minus $failures failures is $(( files - ${failures:-0} )) but $rows rows were inserted"
    fi
    replace_from_staging enron_emails "$s"

    ch_query "INSERT INTO \`$DB\`.enron_files (archive, bytes, source_files, rows_loaded, parse_failures, loaded_at)
              VALUES ('$(basename "$tar")', $bytes, $files, $rows, ${failures:-0}, now())" >/dev/null
    log "enron_emails: $(printf "%'d" "$rows") messages"
}
