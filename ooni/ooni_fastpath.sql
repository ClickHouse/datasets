-- OONI: every network measurement OONI Probe volunteers have contributed since 2012, one row per
-- measurement, with the verdict OONI's own fastpath pipeline reached on it - the table behind OONI
-- Explorer's anomaly and confirmed-blocking counts. CC BY-NC-SA 4.0: see LICENSE-ooni.md.
--
-- Two sources, recorded in `source`. 'export' rows are OONI's own CSV export of this table
-- (s3://ooni-data-eu-fra/clickhouse_export/csv/), which covers 2012-12 to 2025-05-20 and carries
-- every column. 'api' rows come from api.ooni.io for the days the export does not cover; the API
-- gives the identity, network, verdict and scores of a measurement but not the probe software,
-- platform, runtime or helper columns, which are empty or zero on those rows.
--
-- ReplacingMergeTree on the measurement, so an export month loaded twice by an interrupted run
-- collapses rather than doubles. API days are inserted with an anti-join against the day already
-- here and need no FINAL. The day leads the sort key, so a date range prunes before anything else
-- and the loader's per-day anti-join reads only that day.
ATTACH TABLE datasets.ooni_fastpath UUID '360a6f00-2b7a-54be-bcff-db9b382a4c36'
(
    measurement_uid String COMMENT 'OONI''s identifier of the measurement; https://explorer.ooni.org/m/<measurement_uid> shows it',
    report_id String COMMENT 'The probe''s run of one test; a run of web_connectivity over a test list is one report of many measurements',
    input String COMMENT 'What was tested: a URL for web_connectivity, a resolver URL for dnscheck, empty for tests without input',
    probe_cc LowCardinality(String) COMMENT 'Country of the probe, ISO 3166-1 alpha-2; ZZ when unknown',
    probe_asn UInt32 COMMENT 'Autonomous system of the probe''s network - the ISP',
    test_name LowCardinality(String) COMMENT 'web_connectivity, telegram, whatsapp, signal, tor, psiphon, dnscheck, ndt, ...',
    test_start_time DateTime('UTC') COMMENT 'When the report started; for api rows, read from the report_id',
    measurement_start_time DateTime('UTC'),
    filename String COMMENT 'Legacy, mostly empty',
    scores String COMMENT 'The fastpath scoring as JSON: blocking_general/global/country/isp/local and test-specific keys',
    platform LowCardinality(String) COMMENT 'android, ios, linux, macos, windows; empty on api rows',
    anomaly Bool COMMENT 'The measurement shows signs of interference - not proof of it',
    confirmed Bool COMMENT 'Blocking confirmed, typically by a known block page fingerprint',
    msm_failure Bool COMMENT 'The measurement itself failed and says nothing about blocking',
    domain String COMMENT 'Host of the input URL; for api rows, domain(input)',
    software_name LowCardinality(String) COMMENT 'ooniprobe-android, ooniprobe-cli, ...; empty on api rows',
    software_version LowCardinality(String),
    control_failure LowCardinality(String),
    blocking_general Float32,
    is_ssl_expected Int8,
    page_len Int32,
    page_len_ratio Float32,
    server_cc LowCardinality(String),
    server_asn UInt32,
    server_as_name LowCardinality(String),
    test_version LowCardinality(String),
    architecture LowCardinality(String),
    engine_name LowCardinality(String),
    engine_version LowCardinality(String),
    test_runtime Float32 COMMENT 'Seconds',
    blocking_type LowCardinality(String) COMMENT 'For web_connectivity: dns, tcp_ip, http-failure, http-diff',
    test_helper_address LowCardinality(String),
    test_helper_type LowCardinality(String),
    ooni_run_link_id Nullable(UInt64) COMMENT 'The OONI Run link the measurement was started from, if any',
    source LowCardinality(String) COMMENT '''export'': OONI''s CSV export, every column; ''api'': api.ooni.io, no software/platform/runtime columns'
)
ENGINE = ReplacingMergeTree
ORDER BY (toDate(measurement_start_time), probe_cc, test_name, measurement_start_time, measurement_uid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
