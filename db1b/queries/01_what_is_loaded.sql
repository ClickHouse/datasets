-- What is loaded, quarter by quarter, from the ledger. Each row is one BTS file and the rows it
-- held; the monitor checks every number here against the tables themselves.
SELECT
    table_name,
    min(year * 10 + quarter) AS first_quarter,
    max(year * 10 + quarter) AS last_quarter,
    count() AS quarters,
    sum(rows) AS rows,
    formatReadableSize(sum(source_bytes)) AS downloaded,
    max(loaded_at) AS last_loaded
FROM db1b_quarters FINAL
GROUP BY table_name
ORDER BY table_name;
