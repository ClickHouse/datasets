-- Finding every host whose name mentions something, across 1.3 billion rows.
--
-- `hasToken` is what reads the text index on `domain`; LIKE and position() do not, and scan the
-- whole column instead. Measured on this table:
--
--     hasToken(domain, 'clickhouse')     213 rows    0 B read      0.0 s
--     domain LIKE '%clickhouse%'         310 rows    1.21 GiB     4.4 s
--
-- The index answers without reading any of the column at all - `read_bytes` is literally zero,
-- which is the only reliable way to tell an index was used (EXPLAIN indexes = 1 prints no
-- Indexes section at all when there is no primary key condition, so its absence proves nothing).
--
-- The two counts differ, and the difference is the point rather than a defect. The tokenizer
-- splits on non-alphanumerics, so a hostname becomes its labels and the pieces of them:
-- `web-01.clickhouse.cloud` yields `web`, `01`, `clickhouse`, `cloud`. `hasToken` matches whole
-- tokens, so it finds those 213 and not a name like `myclickhousebox.example.com`, where the
-- string is buried inside a longer label. LIKE catches those too, at the cost of reading
-- everything. Which you want depends on the question; if it is the substring, the honest version
-- is to narrow with the index first and only then apply LIKE to what survives.
SELECT ip, domain
FROM reversedns
WHERE hasToken(domain, 'clickhouse')
ORDER BY ip
LIMIT 1000;
