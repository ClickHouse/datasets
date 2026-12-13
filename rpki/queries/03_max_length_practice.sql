-- How operators actually set max_length. A ROA where max_length equals the prefix length pins the
-- announcement exactly; a wide gap leaves room for more specifics - and for hijacks of them.
SELECT max_length - prefix_length AS slack, count() AS roas,
       round(100 * count() / sum(count()) OVER (), 2) AS pct
FROM rpki_roas
WHERE snapshot_date = (SELECT max(snapshot_date) FROM rpki_roas)
  AND tal IN ('afrinic','apnic','arin','lacnic','ripencc')
GROUP BY slack ORDER BY roas DESC LIMIT 1000;
