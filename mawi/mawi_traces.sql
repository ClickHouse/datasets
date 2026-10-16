-- Twenty-seven years of packet traces from a transit link, as WIDE's own analysis of them.
--
-- The MAWI archive is a packet capture of a Japanese academic backbone link, taken every day and
-- published: an hour at a time from 1999, fifteen minutes a day from 2006. The captures themselves
-- are tens of terabytes of pcap. This table is WIDE's per-trace analysis of each one - how much
-- traffic, how many packets, how fast, and (on the older traces) how many flows and addresses.
--
-- Read down this table and you are reading the internet change: 2.64 Mbps and 3.6 million packets
-- an hour in May 1999; 811 Mbps and 151 million packets in fifteen minutes in January 2026.
--
-- flows, avg_packets_per_flow and the address counts are null on the recent traces. They are not
-- missing data - WIDE moved those figures to separate linked pages in the later years, while the
-- older pages carried everything inline - and a null here means "this page did not report it".
ATTACH TABLE datasets.mawi_traces UUID '17a236cb-60df-5dcd-b54c-31df76f089f8'
(
    samplepoint LowCardinality(String),         -- A through G; which link and era
    trace_id String,                            -- YYYYMMDDHHMM, the archive's own identifier
    start_time DateTime,
    end_time Nullable(DateTime),
    total_seconds Float64,                      -- 900 for the daily traces, ~3600 for the hourly
    packets Float64,
    captured_mb Float64,                        -- bytes actually captured, truncated to cap_len
    file_size_mb Float64,
    cap_size_mb Float64,
    cap_len Nullable(UInt32),                   -- bytes kept per packet; payload is cut off here
    avg_rate_mbps Float64,
    stddev_mbps Nullable(Float64),
    flows Nullable(UInt64),                     -- unique src/dst pairs; older traces only
    avg_packets_per_flow Nullable(Float64),
    ipv4_addresses Nullable(UInt64),
    ipv6_addresses Nullable(UInt64),
    dump_file String
)
ENGINE = MergeTree
ORDER BY (samplepoint, trace_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
