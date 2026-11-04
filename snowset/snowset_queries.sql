-- Every query that ran on Snowflake over fourteen days in 2018: ~70 million of them, from all
-- customers, with the full per-query resource profile behind each one.
--
-- This is the dataset from "Building An Elastic Query Engine on Disaggregated Storage" (NSDI '20),
-- and it is unusual in what it measures. Most query logs record how long something took. This one
-- records where the time went - ninety-odd counters per query splitting the work across CPU, local
-- SSD, S3 and the network, and splitting the blocked time by what it was blocked on. The `prof_*`
-- columns are that profile: `prof_cpu` against `prof_persistent_read_s3` against
-- `prof_data_exchange_net` says whether a query was compute-bound, bound on remote storage, or
-- bound on shuffling intermediate data between workers. The `*_rso` columns break the same time
-- down by relational operator.
--
-- There is no SQL text and no customer identity. A warehouse is an anonymised 64-bit id, and the
-- only thing tying queries together is having run in the same one.
--
-- Column names are snake_case here and camelCase upstream. Three do not match the published
-- schema.md at all: the CSV carries `compilationTime`, `ioRemoteExternalReadBytes` and
-- `ioRemoteExternalReadRequests`, while the documentation lists `profOtherRso`,
-- `readBytesRemoteExternal` and `readRequestsRemoteExternal`. The data wins - the two renamed
-- columns keep the documented meaning, `compilation_time` is undocumented and duplicates
-- `duration_compiling` in every row sampled, and `prof_other_rso` does not exist.
ATTACH TABLE datasets.snowset_queries UUID '33ce540a-7dcb-5589-ace2-70f3b9069cbd'
(
    query_id UInt64,  -- Query identifier (anonymized). Uniquely identifies a given query.
    warehouse_id UInt64,  -- Identifier of warehouse (anonymized) in which the query ran. Queries that ran in the same warehouse will have the same warehouseId
    database_id Nullable(UInt64),  -- Unique identifier of database that this query is associated with.
    created_time DateTime64(3, 'UTC'),  -- Timestamp at which query is created / enters the system
    end_time DateTime64(3, 'UTC'),  -- Timestamp at which query is fully complete
    duration_total Int64,  -- Total end-to-end duration of query (milliseconds)
    duration_exec Int64,  -- Time spent for actual query execution (worker processes running) (milliseconds)
    duration_control_plane Int64,  -- Time spent in control plane operations (milliseconds)
    duration_compiling Int64,  -- Time spent for query compilation (milliseconds)
    compilation_time Int64,
    schedule_time Int64,  -- Time spent for query to start executing after it entered the system
    server_count Int32,  -- Number of servers used for query execution.
    exec_time Int64,  -- Query compute execution duration.
    warehouse_size Int32,  -- Size of warehouse in which this query is executing
    per_server_cores Int32,  -- Maximum number of cores this query is allowed to use for compute
    persistent_read_bytes_s3 Int64,  -- Persistent data bytes read from S3 (size post-compression) (bytes)
    persistent_read_requests_s3 Int64,  -- Total number of Persistent data read requests to S3
    persistent_read_bytes_cache Int64,  -- Persistent data bytes read from cache (persistent data is opportunisitically cached in the eph. storage system) (size post-compression) (bytes)
    persistent_read_requests_cache Int64,  -- Total number of Persistent data read requests from cache (persistent data is opportunistically cached in the eph. storage system)
    persistent_write_bytes_cache Int64,  -- Persistent data bytes written to cache (persistent data is opportunistically cached in the eph. storage system) (size post-compression) (bytes)
    persistent_write_requests_cache Int64,  -- Total number of Persistent data write requests to cache (persistent data is opportunistically cached in the eph. storage system)
    persistent_write_bytes_s3 Int64,  -- Persistent data bytes written to S3 (size post-compression) (bytes)
    persistent_write_requests_s3 Int64,  -- Total number of Persistent data write requests to S3 (persistent data is opportunistically cached in the eph. storage system)
    int_data_write_bytes_local_ssd Int64,  -- Intermediate data bytes spilled to Local SSD (size post-compression) (bytes)
    int_data_write_requests_local_ssd Int64,  -- Total number of intermediate data write requests to Local SSD
    int_data_read_bytes_local_ssd Int64,  -- Intermediate data bytes read from Local SSD (size post-compression) (bytes)
    int_data_read_requests_local_ssd Int64,  -- Total number of intermediate data read requests from Local SSD
    int_data_write_bytes_s3 Int64,  -- Intermediate data bytes spilled to S3 (size post-compression) (bytes)
    int_data_write_requests_s3 Int64,  -- Total number of intermediate data write requests to S3
    int_data_read_bytes_s3 Int64,  -- Intermediate data bytes read from Local SSD (size post-compression) (bytes)
    int_data_read_requests_s3 Int64,  -- Total number of intermediate data read requests from S3
    int_data_write_bytes_uncompressed Int64,  -- Intermediate data bytes spilled to Local SSD / S3 (size pre-compression) (bytes)
    io_remote_external_read_bytes Int64,
    io_remote_external_read_requests Int64,
    int_data_net_received_bytes Int64,  -- Intermediate data exchange over network recveived bytes (size post-compression) (bytes)
    int_data_net_sent_bytes Int64,  -- Intermediate data exchange over network sent bytes (size post-compression) (bytes)
    int_data_net_sent_requests Int64,  -- Intermediate data exchange total number of network requests
    int_data_net_sent_bytes_uncompressed Int64,  -- Intermediate data exchange over network sent bytes (size pre-compression) (bytes)
    produced_rows Int64,  -- Number of produced rows in output set.
    returned_rows Int64,  -- Number of rows returned by this job
    file_stolen_count Int64,  -- Total number of files stolen by worker nodes (work stealing).
    remote_seq_scan_file_ops Int64,
    local_seq_scan_file_ops Int64,  -- Sequential scan file operations.
    local_write_file_ops Int64,  -- Local write file operations.
    remote_skip_scan_file_ops Int64,  -- Number of times fdn files were scanned
    remote_write_file_ops Int64,
    files_created Int64,  -- Number of files created by query.
    scan_assigned_bytes Int64,  -- Should be equivalent to scanBytes (bytes)
    scan_assigned_files Int64,  -- Total number of files to be scanned after pruning (bytes)
    scan_bytes Int64,  -- Total number of bytes scanned from files (bytes)
    scan_files Int64,  -- Same as scanAssignedFiles (bytes)
    scan_original_files Int64,  -- Total number of files in the table before pruning
    user_cpu_time Int64,  -- User CPU time summed across all worker processes (microseconds)
    system_cpu_time Int64,  -- Kernel CPU time summed across all worker processes (microseconds)
    prof_idle Int64,  -- CPU Idle time (milliseconds)
    prof_cpu Int64,  -- CPU busy time (milliseconds)
    prof_persistent_read_cache Int64,  -- Time blocked on persistent data read from cache (milliseconds)
    prof_persistent_write_cache Int64,  -- Time blocked on persistent data write to cache (milliseconds)
    prof_persistent_read_s3 Int64,  -- Time blocked on persistent data read from S3 (milliseconds)
    prof_persistent_write_s3 Int64,  -- Time blocked on persistent data write to S3 (milliseconds)
    prof_int_data_read_local_ssd Int64,  -- Time blocked on intermediate data read from local SSD (milliseconds)
    prof_int_data_write_local_ssd Int64,  -- Time blocked on intermediate data write to local SSD (milliseconds)
    prof_int_data_read_s3 Int64,  -- Time blocked on intermediate data read from S3 (milliseconds)
    prof_int_data_write_s3 Int64,  -- Time blocked on intermediate data write to S3 (milliseconds)
    prof_remote_ext_read Int64,
    prof_remote_ext_write Int64,
    prof_res_write_s3 Int64,  -- Time blocked on writing result to S3 (milliseconds)
    prof_fs_meta Int64,  -- Time blocked on filesystem metadata operations (milliseconds)
    prof_data_exchange_net Int64,  -- Time blocked on network for intermediate data exchange (milliseconds)
    prof_data_exchange_msg Int64,  -- Time blocked on network for intermediate data exchange (milliseconds)
    prof_control_plane_msg Int64,  -- Time blocked on network for communication with control plane (cloud services) (milliseconds)
    prof_os Int64,  -- CPU time spent in kernel mode processing (milliseconds)
    prof_mutex Int64,  -- CPU time spent contending for mutexes (milliseconds)
    prof_setup Int64,  -- Time spent in worker process setup (milliseconds)
    prof_setup_mesh Int64,  -- Time spent in setting up the mesh of network connections among worker processes (milliseconds)
    prof_teardown Int64,  -- Time spent in teardown operartions (milliseconds)
    prof_scan_rso Int64,  -- Scan operators profiled time (milliseconds)
    prof_xt_scan_rso Int64,  -- External scan operators profiled time (milliseconds)
    prof_proj_rso Int64,  -- Projection operators profiled time (milliseconds)
    prof_sort_rso Int64,  -- Sort operators profiled time (milliseconds)
    prof_filter_rso Int64,  -- Filter operators profiled time (milliseconds)
    prof_res_rso Int64,  -- Result operators profiled time (milliseconds)
    prof_dml_rso Int64,  -- DML operators profiled time (milliseconds)
    prof_hj_rso Int64,  -- Hash-join operators profiled time (milliseconds)
    prof_buf_rso Int64,  -- Buffer operators profiled time (milliseconds)
    prof_flat_rso Int64,  -- Flatten operators profiled time (milliseconds)
    prof_bloom_rso Int64,  -- Bloom filter operators profiled time (milliseconds)
    prof_agg_rso Int64,  -- Aggregate operators profiled time (milliseconds)
    prof_band_rso Int64,  -- Band-join operators profiled time (milliseconds)
    prof_percentile_rso Int64,  -- Percentile operators profiled time (milliseconds)
    prof_udtf_rso Int64,  -- User defined table operators profiled time (milliseconds)
    memory_used Int64,  -- Memory used across all worker processes (bytes)
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
-- A workload is one warehouse's queries in time order, which is how almost every question here is
-- asked. query_id is last only to make the key unique.
ORDER BY (warehouse_id, created_time, query_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
