-- Three months of query metadata from the Amazon Redshift fleet: 441 million queries from 200
-- provisioned and 200 serverless instances, sampled in 2024.
--
-- No SQL text. Every query is reduced to what it did - how long it compiled, queued and ran, how
-- many bytes it scanned and spilled, how many joins and scans and aggregations were in its plan,
-- and which anonymised table ids it touched. `feature_fingerprint` is a hash of the query shape, so
-- repeated executions of the same query are findable without the query itself being recoverable.
--
-- The sample is deliberately biased: instances were picked by a "busy-ness" score to give a diverse
-- set of workloads worth studying one at a time. It is not a representative sample of Redshift, and
-- any statement of the form "x% of Redshift queries..." drawn from this table is wrong. What it is
-- good for is what it was published for - building benchmarks that look like real workloads, and
-- training things like workload forecasters.
--
-- `instance_id` leads the sort key because a workload is one instance's queries in time order, and
-- that is how nearly every question here is asked.
ATTACH TABLE datasets.redset_queries UUID '5b427610-b7a5-5007-941a-76f9a7e1f9fb'
(
    source LowCardinality(String),              -- 'provisioned' or 'serverless'
    instance_id UInt32,                         -- one Redshift cluster; ids restart per source
    arrival_timestamp DateTime64(6, 'UTC'),     -- when the query entered the system
    query_id Int64,                             -- unique within an instance, not across the fleet
    user_id Int64,
    database_id Int64,
    cluster_size Nullable(Float32),             -- provisioned only; always null for serverless
    compile_duration_ms Nullable(Float32),      -- null where the query was not compiled
    queue_duration_ms Int64,
    execution_duration_ms Int64,
    feature_fingerprint String,                 -- hash of the query shape; equal means same shape
    was_aborted Bool,
    was_cached Bool,
    cache_source_query_id Nullable(Int32),      -- the query whose result was reused
    query_type LowCardinality(String),          -- select, copy, insert, analyze, ctas, ...
    num_permanent_tables_accessed Nullable(UInt32),
    num_external_tables_accessed Nullable(UInt32),
    num_system_tables_accessed Nullable(UInt32),
    -- Comma-separated upstream; kept as arrays so that "which queries touched table 14908" is an
    -- index-free `has()` rather than a substring match that would also hit 149080.
    read_table_ids Array(UInt64),
    write_table_ids Array(UInt64),
    mbytes_scanned Nullable(Float32),
    mbytes_spilled Nullable(Float32),
    num_joins Int64,
    num_scans Int64,
    num_aggregations Int64,
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (source, instance_id, arrival_timestamp, query_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
