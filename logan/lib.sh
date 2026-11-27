# Logan: per-run assembly statistics for the whole Sequence Read Archive.
#
# s3://logan-pub/stats/logan-seqstats-contigs-v<version>.parquet, public, no credentials. Logan is
# a frozen release - v1.1 covered SRA as of December 2023, v1.2 as of 2025 - so the load is a
# one-off per version: populate takes the newest version file in stats/, and update only checks
# whether a newer one has appeared.
#
# Licence: the AWS Open Data registry entry (pasteur-logan) gives "NCBI Policy and NIH Genomic Data
# Sharing Policy", i.e. the terms of the SRA data it was assembled from. The Logan repository has
# no licence file of its own.

LOGAN_BUCKET="https://logan-pub.s3.amazonaws.com"

# logan_latest -> "<key>\t<version>" of the newest seqstats-contigs file
logan_latest() {
    local xml
    xml="$(curl -fsS --max-time 120 "$LOGAN_BUCKET/?list-type=2&prefix=stats/logan-seqstats-contigs-v")" \
        || die "could not list $LOGAN_BUCKET/stats/"
    sed 's|<Contents>|\n|g' <<<"$xml" | grep -oE '^<Key>stats/logan-seqstats-contigs-v[0-9.]+\.parquet' \
        | sed 's|<Key>||' | sort -V | tail -1 \
        | awk '{v = $0; sub(/.*-v/, "", v); sub(/\.parquet$/, "", v); print $0 "\t" v}'
}

logan_run() {
    local latest key version have src src_n s n
    latest="$(logan_latest)"
    [ -n "$latest" ] || die "no logan-seqstats-contigs-v*.parquet under stats/"
    key="${latest%%$'\t'*}"; version="${latest##*$'\t'}"
    have="$(ch_query "SELECT ifNull(any(version), '') FROM \`$DB\`.logan_versions WHERE version = '$version'")"
    if [ "$have" = "$version" ] && [ "${LOGAN_FORCE:-0}" != 1 ]; then
        log "Logan v$version is already loaded"
        return 0
    fi
    src="s3('$LOGAN_BUCKET/$key', NOSIGN, Parquet)"
    src_n="$(ch_query "SELECT count() FROM $src")"
    log "loading Logan v$version: $src_n runs from $key"
    s="$(create_staging logan_assemblies)"
    ch_query "
        INSERT INTO \`$DB\`.\`$s\`
        SELECT
            assumeNotNull(accession) AS accession,
            if(processing_date_epoch > 0, toDateTime(processing_date_epoch), NULL) AS processed_at,
            toUInt64OrNull(toString(seqstats_contigs_n50)) AS contigs_n50,
            toUInt64OrNull(toString(seqstats_contigs_nbseq)) AS contigs,
            toUInt64OrNull(toString(seqstats_contigs_maxlen)) AS contigs_max_length,
            toUInt64OrNull(toString(seqstats_contigs_sumlen)) AS contigs_total_length,
            toUInt64OrNull(toString(contigs_after_compression_bytes)) AS contigs_zst_bytes,
            toUInt64OrNull(toString(seqstats_unitigs_n50)) AS unitigs_n50,
            toUInt64OrNull(toString(seqstats_unitigs_nbseq)) AS unitigs,
            toUInt64OrNull(toString(seqstats_unitigs_maxlen)) AS unitigs_max_length,
            toUInt64OrNull(toString(seqstats_unitigs_sumlen)) AS unitigs_total_length,
            toUInt64OrNull(toString(unitigs_after_compression_bytes)) AS unitigs_zst_bytes,
            toUInt64OrNull(toString(unitigs_before_compression_bytes)) AS unitigs_raw_bytes
        FROM $src
        WHERE accession IS NOT NULL"
    n="$(table_rows "$s")"
    [ "$n" = "$src_n" ] || die "staged $n of $src_n rows; not swapping"
    replace_from_staging logan_assemblies "$s"
    ch_query "INSERT INTO \`$DB\`.logan_versions VALUES ('$version', '$key', $n, now())"
    log "done: Logan v$version, $n runs"
}
