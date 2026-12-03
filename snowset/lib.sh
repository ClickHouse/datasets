# Snowset: statistics for ~70 million Snowflake queries over fourteen days in 2018, published with
# "Building An Elastic Query Engine on Disaggregated Storage" (NSDI 2020).
# https://github.com/resource-disaggregation/snowset
#
# Two files, served from a university web page rather than object storage:
#   snowset-main.csv.gz   7.1 GB - one row per query, 92 columns
#   ts-explosion.csv.gz   2.8 GB - one row per second per running query, 801,891,730 rows
#
# Both are fetched to disk first rather than read over HTTP. The host is one person's page at
# cs.cornell.edu; a restartable download that touches it once is the polite shape, and the
# alternative - a server-side url() that re-reads the whole 7 GB on every retry - is not.
#
# Note the http:// in the published links 301s to https://. curl follows it with -L; without that
# the "download" is a 169-byte redirect page that then fails to decompress.
#
# License: Apache 2.0.

SNOWSET_BASE="${SNOWSET_BASE:-https://www.cs.cornell.edu/~midhul/snowset}"

# The CSV header is the schema. It does not match the repository's schema.md in three places, so
# the column list is read from the file rather than written out here - see snowset_queries.sql.
# \N is Snowflake's missing value and is CSV-standard for NULL, which ClickHouse already honours.
SNOWSET_READ=(--format_csv_allow_single_quotes 0)

# snowset_load_queries <table>
snowset_load_queries() {
    local t="$1" s
    cd "$WORK_DIR"
    fetch "$SNOWSET_BASE/snowset-main.csv.gz" snowset-main.csv.gz
    s="$(create_staging "$t")"
    # Read column-by-name from the header rather than positionally: three columns are named
    # differently from the published schema, and a positional read would silently shift every
    # measurement by one if upstream ever reorders them.
    ch_insert_local "$s" "$(snowset_queries_select snowset-main.csv.gz)" "${SNOWSET_READ[@]}" \
        || die "snowset-main load failed"
    replace_from_staging "$t" "$s"
}

snowset_queries_select() {
    cat <<SQL
SELECT
    queryId AS query_id, warehouseId AS warehouse_id, databaseId AS database_id,
    createdTime AS created_time, endTime AS end_time,
    durationTotal AS duration_total, durationExec AS duration_exec,
    durationControlPlane AS duration_control_plane, durationCompiling AS duration_compiling,
    compilationTime AS compilation_time, scheduleTime AS schedule_time,
    serverCount AS server_count, execTime AS exec_time, warehouseSize AS warehouse_size,
    perServerCores AS per_server_cores,
    persistentReadBytesS3 AS persistent_read_bytes_s3,
    persistentReadRequestsS3 AS persistent_read_requests_s3,
    persistentReadBytesCache AS persistent_read_bytes_cache,
    persistentReadRequestsCache AS persistent_read_requests_cache,
    persistentWriteBytesCache AS persistent_write_bytes_cache,
    persistentWriteRequestsCache AS persistent_write_requests_cache,
    persistentWriteBytesS3 AS persistent_write_bytes_s3,
    persistentWriteRequestsS3 AS persistent_write_requests_s3,
    intDataWriteBytesLocalSSD AS int_data_write_bytes_local_ssd,
    intDataWriteRequestsLocalSSD AS int_data_write_requests_local_ssd,
    intDataReadBytesLocalSSD AS int_data_read_bytes_local_ssd,
    intDataReadRequestsLocalSSD AS int_data_read_requests_local_ssd,
    intDataWriteBytesS3 AS int_data_write_bytes_s3,
    intDataWriteRequestsS3 AS int_data_write_requests_s3,
    intDataReadBytesS3 AS int_data_read_bytes_s3,
    intDataReadRequestsS3 AS int_data_read_requests_s3,
    intDataWriteBytesUncompressed AS int_data_write_bytes_uncompressed,
    ioRemoteExternalReadBytes AS io_remote_external_read_bytes,
    ioRemoteExternalReadRequests AS io_remote_external_read_requests,
    intDataNetReceivedBytes AS int_data_net_received_bytes,
    intDataNetSentBytes AS int_data_net_sent_bytes,
    intDataNetSentRequests AS int_data_net_sent_requests,
    intDataNetSentBytesUncompressed AS int_data_net_sent_bytes_uncompressed,
    producedRows AS produced_rows, returnedRows AS returned_rows,
    fileStolenCount AS file_stolen_count,
    remoteSeqScanFileOps AS remote_seq_scan_file_ops,
    localSeqScanFileOps AS local_seq_scan_file_ops,
    localWriteFileOps AS local_write_file_ops,
    remoteSkipScanFileOps AS remote_skip_scan_file_ops,
    remoteWriteFileOps AS remote_write_file_ops,
    filesCreated AS files_created,
    scanAssignedBytes AS scan_assigned_bytes, scanAssignedFiles AS scan_assigned_files,
    scanBytes AS scan_bytes, scanFiles AS scan_files, scanOriginalFiles AS scan_original_files,
    userCpuTime AS user_cpu_time, systemCpuTime AS system_cpu_time, memoryUsed AS memory_used,
    profIdle AS prof_idle, profCpu AS prof_cpu,
    profPersistentReadCache AS prof_persistent_read_cache,
    profPersistentWriteCache AS prof_persistent_write_cache,
    profPersistentReadS3 AS prof_persistent_read_s3,
    profPersistentWriteS3 AS prof_persistent_write_s3,
    profIntDataReadLocalSSD AS prof_int_data_read_local_ssd,
    profIntDataWriteLocalSSD AS prof_int_data_write_local_ssd,
    profIntDataReadS3 AS prof_int_data_read_s3,
    profIntDataWriteS3 AS prof_int_data_write_s3,
    profRemoteExtRead AS prof_remote_ext_read, profRemoteExtWrite AS prof_remote_ext_write,
    profResWriteS3 AS prof_res_write_s3, profFsMeta AS prof_fs_meta,
    profDataExchangeNet AS prof_data_exchange_net, profDataExchangeMsg AS prof_data_exchange_msg,
    profControlPlaneMsg AS prof_control_plane_msg,
    profOs AS prof_os, profMutex AS prof_mutex, profSetup AS prof_setup,
    profSetupMesh AS prof_setup_mesh, profTeardown AS prof_teardown,
    profScanRso AS prof_scan_rso, profXtScanRso AS prof_xt_scan_rso,
    profProjRso AS prof_proj_rso, profSortRso AS prof_sort_rso,
    profFilterRso AS prof_filter_rso, profResRso AS prof_res_rso, profDmlRso AS prof_dml_rso,
    profHjRso AS prof_hj_rso, profBufRso AS prof_buf_rso, profFlatRso AS prof_flat_rso,
    profBloomRso AS prof_bloom_rso, profAggRso AS prof_agg_rso, profBandRso AS prof_band_rso,
    profPercentileRso AS prof_percentile_rso, profUdtfRso AS prof_udtf_rso,
    now() AS retrieved_at
FROM file('$1', CSVWithNames)
SQL
}

# snowset_load_seconds <table>
# 801,891,730 rows of (second, query id) and nothing else. Loaded in one pass with a large insert
# block: the rows are 12 bytes wide, so the default block size would make tens of thousands of
# tiny parts out of a file that should land in a handful.
snowset_load_seconds() {
    local t="$1" s
    cd "$WORK_DIR"
    fetch "$SNOWSET_BASE/ts-explosion.csv.gz" ts-explosion.csv.gz
    s="$(create_staging "$t")"
    CH_INSERT_ARGS=(--min_insert_block_size_rows 80000000 --min_insert_block_size_bytes 2000000000
                    --max_insert_threads 4)
    ch_insert_local "$s" "
        SELECT toDateTime(sec, 'UTC') AS sec, toUInt64(queryId) AS query_id, now() AS retrieved_at
        FROM file('ts-explosion.csv.gz', CSVWithNames, 'sec String, queryId UInt64')" \
        --max_threads 8 || { unset CH_INSERT_ARGS; die "ts-explosion load failed"; }
    unset CH_INSERT_ARGS
    replace_from_staging "$t" "$s"
}
