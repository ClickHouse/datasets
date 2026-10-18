-- What BACI is for, shown by what it removes.
--
-- In raw Comtrade every flow exists twice - once as A's export and once as B's import - and the
-- two disagree. BACI publishes one reconciled number per (year, exporter, importer, product),
-- so each flow appears exactly once and this returns zero duplicates. The count of distinct
-- directed pairs against undirected pairs shows how much trade is genuinely two-way.
SELECT count() AS flows,
       uniqExact((exporter, importer, product)) AS distinct_directed,
       uniqExact((least(exporter, importer), greatest(exporter, importer), product)) AS distinct_undirected,
       round(100.0 * (distinct_directed - distinct_undirected) / distinct_directed, 1) AS pct_two_way
FROM baci
WHERE year = 2023;
