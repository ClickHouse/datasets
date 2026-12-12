-- RPKI adoption, as the repository itself recorded it: distinct signed prefixes on the first day
-- of each quarter, by trust anchor.
SELECT snapshot_date, tal, uniqExact((prefix_ip, prefix_length)) AS signed_prefixes
FROM rpki_roas
WHERE tal IN ('afrinic','apnic','arin','lacnic','ripencc')
  AND toDayOfMonth(snapshot_date) = 1 AND toMonth(snapshot_date) IN (1,4,7,10)
GROUP BY snapshot_date, tal ORDER BY snapshot_date, tal
FORMAT Chart
SETTINGS chart_series = 'tal';
