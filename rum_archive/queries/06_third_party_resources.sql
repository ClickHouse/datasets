-- What pages pull in from elsewhere, and how slow it is. The resources table is the only public
-- dataset that measures third parties from inside the browser rather than from a synthetic test.
--
-- `fetches` is the count and `totalavg`/`totalcount` are the load time; the alias deliberately
-- does not repeat a column name, because one that does shadows it for the ORDER BY below.
SELECT initiatortype,
       formatReadableQuantity(sum(fetches)) AS requests,
       round(sum(totalavg * totalcount) / sum(totalcount)) AS mean_load_ms
FROM rum_archive_resources
WHERE totalcount > 0 AND initiatortype != ''
GROUP BY initiatortype
ORDER BY sum(fetches) DESC
LIMIT 1000;
