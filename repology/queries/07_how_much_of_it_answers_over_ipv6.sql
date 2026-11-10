-- The share of the free-software web that is reachable without IPv4.
--
-- Repology checks every URL twice, once over each protocol, and keeps the running totals. The
-- ratio of `num_links_alive_ipv6` to `num_links_alive` is therefore a measurement rather than
-- a survey: of the URLs that answer at all, how many answer over IPv6.
--
-- It is 64% and it moves slowly: the gap is the long tail of project homepages on hosting that
-- never turned IPv6 on, since the large forges have had it for years.
--
-- The series is short. `repology_statistics_history` goes back to 2017, but the link counters
-- in it start on 2026-05-14, when the rewritten link checker began reporting them, which is
-- what the WHERE clause is really selecting.
SELECT toStartOfMonth(ts) AS month,
       argMax(num_links_checkable, ts) AS checkable,
       argMax(num_links_alive, ts) AS answering,
       argMax(num_links_alive_ipv6, ts) AS answering_over_ipv6,
       round(100 * argMax(num_links_alive_ipv6, ts) / argMax(num_links_alive, ts), 1) AS pct_ipv6
FROM repology_statistics_history
WHERE num_links_alive > 0
GROUP BY month
ORDER BY month;
