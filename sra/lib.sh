# The Sequence Read Archive's metadata: what has been sequenced, by whom, on what, from where.
#
# Two sources, both rebuilt by NCBI daily, neither needing credentials:
#
#   s3://sra-pub-metadata-us-east-1/sra/metadata/   ~30 Parquet objects, ~14 GB, one row per public
#       run - NCBI's own denormalised table, published for Athena (AWS Open Data registry "ncbi-sra")
#   https://ftp.ncbi.nlm.nih.gov/sra/reports/Metadata/SRA_Accessions.tab   ~33 GB of TSV, every
#       accession SRA has issued, of every type and status
#
# NCBI places no restrictions on the use or redistribution of this metadata. The reads themselves
# (tens of petabytes) are not here; `logan` has assembly statistics for every run.
#
# Both tables are replaced whole on each load: runs are suppressed and studies re-released, so an
# append would keep what NCBI has withdrawn.

source "$REPO_ROOT/lib/bio/tools.sh"

SRA_BUCKET="https://sra-pub-metadata-us-east-1.s3.amazonaws.com"
SRA_PREFIX="sra/metadata/"
SRA_ACCESSIONS_URL="https://ftp.ncbi.nlm.nih.gov/sra/reports/Metadata/SRA_Accessions.tab"

# sra_have <table> <source epoch> -> 0 if that publication is already loaded
sra_have() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.sra_snapshots FINAL
                   WHERE table_name = '$1' AND source_modified = toDateTime($2)")" != 0 ]
}

sra_snapshot() { # <table> <epoch> <bytes> <source rows> <rows>
    ch_query "INSERT INTO \`$DB\`.sra_snapshots VALUES ('$1', toDateTime($2), $3, $4, $5, now())"
}

# sra_list_runs -> "<key>\t<epoch>\t<bytes>" per object, from the bucket's own listing.
# Dies on an empty listing: a refused listing must not look like "nothing to load".
sra_list_runs() {
    local xml
    xml="$(curl -fsS --max-time 120 "$SRA_BUCKET/?list-type=2&prefix=$SRA_PREFIX")" \
        || die "could not list $SRA_BUCKET/$SRA_PREFIX"
    grep -q '<IsTruncated>false</IsTruncated>' <<<"$xml" \
        || die "the listing of $SRA_PREFIX is truncated; it has grown past 1,000 objects"
    # One <Contents> per line, then each field on its own: S3 has added elements between ETag and
    # Size (ChecksumAlgorithm, ChecksumType) and may add more, so no fixed sequence is assumed.
    sed 's|<Contents>|\n|g' <<<"$xml" | grep '^<Key>' \
        | sed -E 's|^<Key>([^<]+)</Key>.*<LastModified>([^<]+)</LastModified>.*<Size>([0-9]+)</Size>.*|\1\t\2\t\3|' \
        | while IFS=$'\t' read -r k lm sz; do
              [ "$k" != "$SRA_PREFIX" ] || continue
              printf '%s\t%s\t%s\n' "$k" "$(date -u -d "$lm" +%s)" "$sz"
          done
}

sra_load_runs() {
    local list n_obj epoch bytes src s n
    list="$(sra_list_runs)"
    n_obj="$(grep -c . <<<"$list" || true)"
    [ "$n_obj" -ge 10 ] || die "only $n_obj objects under $SRA_PREFIX"
    epoch="$(cut -f2 <<<"$list" | sort -n | tail -1)"
    bytes="$(awk -F'\t' '{s += $3} END {print s}' <<<"$list")"
    if [ "${SRA_FORCE:-0}" != 1 ] && sra_have sra_runs "$epoch"; then
        log "sra_runs: the $(date -u -d "@$epoch" +%F) metadata is already loaded"
        return 0
    fi
    # NCBI rewrites every object of the table in one go. A listing that mixes days means we caught
    # it mid-rewrite; loading then would mix two days' tables.
    if [ $(( epoch - $(cut -f2 <<<"$list" | sort -n | head -1) )) -gt 21600 ]; then
        die "the objects under $SRA_PREFIX span more than six hours; NCBI is probably rewriting them"
    fi
    src="s3('$SRA_BUCKET/$SRA_PREFIX*', NOSIGN, Parquet)"
    # Counted from the Parquet footers, independently of the insert.
    local src_n; src_n="$(ch_query "SELECT count() FROM $src")"
    log "sra_runs: $n_obj objects, $bytes bytes, $src_n rows, from $(date -u -d "@$epoch" '+%F %T')"

    s="$(create_staging sra_runs)"
    ch_query "
        INSERT INTO \`$DB\`.\`$s\`
        SELECT
            ifNull(acc, '') AS acc,
            ifNull(assay_type, '') AS assay_type,
            ifNull(center_name, '') AS center_name,
            ifNull(consent, '') AS consent,
            ifNull(experiment, '') AS experiment,
            ifNull(sample_name, '') AS sample_name,
            ifNull(instrument, '') AS instrument,
            ifNull(librarylayout, '') AS librarylayout,
            ifNull(libraryselection, '') AS libraryselection,
            ifNull(librarysource, '') AS librarysource,
            ifNull(platform, '') AS platform,
            ifNull(sample_acc, '') AS sample_acc,
            ifNull(biosample, '') AS biosample,
            ifNull(organism, '') AS organism,
            ifNull(sra_study, '') AS sra_study,
            releasedate,
            ifNull(bioproject, '') AS bioproject,
            toUInt32OrNull(toString(mbytes)) AS mbytes,
            toDateTime64(loaddate, 3, 'UTC') AS loaddate,
            toUInt32OrNull(toString(avgspotlen)) AS avgspotlen,
            toUInt32OrNull(toString(mbases)) AS mbases,
            toUInt32OrNull(toString(insertsize)) AS insertsize,
            ifNull(library_name, '') AS library_name,
            arrayMap(x -> ifNull(x, ''), biosamplemodel_sam) AS biosamplemodel_sam,
            arrayMap(x -> ifNull(x, ''), collection_date_sam) AS collection_date_sam,
            ifNull(geo_loc_name_country_calc, '') AS geo_loc_name_country_calc,
            ifNull(geo_loc_name_country_continent_calc, '') AS geo_loc_name_country_continent_calc,
            arrayMap(x -> ifNull(x, ''), geo_loc_name_sam) AS geo_loc_name_sam,
            arrayMap(x -> ifNull(x, ''), ena_first_public_run) AS ena_first_public_run,
            arrayMap(x -> ifNull(x, ''), ena_last_update_run) AS ena_last_update_run,
            arrayMap(x -> ifNull(x, ''), sample_name_sam) AS sample_name_sam,
            arrayMap(x -> ifNull(x, ''), datastore_filetype) AS datastore_filetype,
            arrayMap(x -> ifNull(x, ''), datastore_provider) AS datastore_provider,
            arrayMap(x -> ifNull(x, ''), datastore_region) AS datastore_region,
            mapFromArrays(arrayMap(x -> ifNull(x.1, ''), attributes), arrayMap(x -> ifNull(x.2, ''), attributes)) AS attributes,
            run_file_version
        FROM $src
        SETTINGS max_insert_threads = 4, min_insert_block_size_rows = 20000000,
                 min_insert_block_size_bytes = 2000000000"
    n="$(table_rows "$s")"
    [ "$n" = "$src_n" ] || die "sra_runs: staged $n rows of $src_n; not swapping"
    replace_from_staging sra_runs "$s"
    sra_snapshot sra_runs "$epoch" "$bytes" "$src_n" "$n"
    log "sra_runs: $n runs"
}

# SRA_Accessions.tab, positionally: its header is checked against this list first, and the columns
# are named here, because a name-matched read fills a renamed column with defaults in silence.
# The file is raw TSV, not escaped TSV: a centre named 'Istituto di Ricerche Farmacologiche
# \"Mario Negri\' ends in a backslash, which the escaped reader takes for an escaped tab - row
# 8,225,195 of the 2026-11-26 file. Read as TSVRaw.
SRA_ACC_HEADER=$'Accession\tSubmission\tStatus\tUpdated\tPublished\tReceived\tType\tCenter\tVisibility\tAlias\tExperiment\tSample\tStudy\tLoaded\tSpots\tBases\tMd5sum\tBioSample\tBioProject\tReplacedBy'
SRA_ACC_STRUCTURE='accession String, submission String, status String, updated String, published String, received String, type String, center String, visibility String, alias String, experiment String, sample String, study String, loaded String, spots String, bases String, md5sum String, biosample String, bioproject String, replaced_by String'

# sra_accessions_due -> 0 when the newest sra_accessions load is at least SRA_ACCESSIONS_DAYS old.
# NCBI rewrites the file daily, but it is 33 GB; a weekly reload is what this table needs.
sra_accessions_due() {
    [ "$(ch_query "SELECT ifNull(max(loaded_at), toDateTime(0)) < now() - INTERVAL ${SRA_ACCESSIONS_DAYS:-6} DAY
                   FROM \`$DB\`.sra_snapshots FINAL WHERE table_name = 'sra_accessions'")" = 1 ]
}

sra_load_accessions() {
    local h epoch bytes header s n got
    h="$(bio_head "$SRA_ACCESSIONS_URL")"; epoch="${h%%$'\t'*}"; bytes="${h##*$'\t'}"
    if [ "${SRA_FORCE:-0}" != 1 ] && sra_have sra_accessions "$epoch"; then
        log "sra_accessions: the $(date -u -d "@$epoch" +%F) file is already loaded"
        return 0
    fi
    header="$(curl -fsS -A "$BIO_UA" -r 0-4095 "$SRA_ACCESSIONS_URL" | head -1 | tr -d '\r')" || true
    [ "$header" = "$SRA_ACC_HEADER" ] || die "SRA_Accessions.tab has a new header: $header"
    log "sra_accessions: streaming $bytes bytes from $(date -u -d "@$epoch" '+%F %T')"

    s="$(create_staging sra_accessions)"
    # Streamed, not downloaded: 33 GB, and the local volume is the scarce resource on this host.
    # curl --fail and pipefail make a broken transfer fail the load; the byte count it reports is
    # checked against Content-Length as well, because a connection closed cleanly mid-file would
    # otherwise look like a short file.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 50000000 --min_insert_block_size_bytes 2000000000)
    curl -fsS -A "$BIO_UA" -w '%{stderr}bytes=%{size_download}\n' "$SRA_ACCESSIONS_URL" \
            2> "$WORK_DIR/accessions.curl" \
        | ch_insert_local "$s" "
            SELECT
                type, accession, submission, status, visibility,
                parseDateTimeBestEffortOrNull(nullIf(updated, '-')) AS updated,
                parseDateTimeBestEffortOrNull(nullIf(published, '-')) AS published,
                parseDateTimeBestEffortOrNull(nullIf(received, '-')) AS received,
                if(center = '-', '', center) AS center,
                if(alias = '-', '', alias) AS alias,
                if(experiment = '-', '', experiment) AS experiment,
                if(sample = '-', '', sample) AS sample,
                if(study = '-', '', study) AS study,
                toUInt8OrNull(loaded) AS loaded,
                toUInt64OrNull(spots) AS spots,
                toUInt64OrNull(bases) AS bases,
                if(md5sum = '-', '', md5sum) AS md5sum,
                if(biosample = '-', '', biosample) AS biosample,
                if(bioproject = '-', '', bioproject) AS bioproject,
                if(replaced_by = '-', '', replaced_by) AS replaced_by
            FROM table" \
            --input-format TSVRaw --structure "$SRA_ACC_STRUCTURE" --input_format_tsv_skip_first_lines 1 \
        || die "sra_accessions: the load failed: $(tr '\n' ' ' < "$WORK_DIR/accessions.curl")"
    got="$(grep -o '^bytes=[0-9]*' "$WORK_DIR/accessions.curl" | cut -d= -f2)"
    [ "$got" = "$bytes" ] || die "sra_accessions: received $got of $bytes bytes; not swapping"
    n="$(table_rows "$s")"
    [ "$n" -gt 100000000 ] || die "sra_accessions: only $n rows staged; not swapping"
    replace_from_staging sra_accessions "$s"
    sra_snapshot sra_accessions "$epoch" "$bytes" "$n" "$n"
    log "sra_accessions: $n accessions"
}
