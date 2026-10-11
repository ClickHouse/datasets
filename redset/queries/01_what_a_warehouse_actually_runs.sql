-- What the fleet actually does, which is the dataset's whole argument against TPC-style
-- benchmarks: the workload is not analytic SELECTs. Ingest, maintenance and metadata traffic are
-- most of the query count, and a benchmark made only of SELECTs is modelling a minority.
SELECT
    query_type,
    count() AS queries,
    round(100 * count() / sum(count()) OVER (), 2) AS pct,
    round(quantile(0.5)(execution_duration_ms)) AS median_ms,
    round(quantile(0.99)(execution_duration_ms)) AS p99_ms,
    bar(count(), 0, 200000000, 40) AS chart
FROM redset_queries
GROUP BY query_type ORDER BY queries DESC;
