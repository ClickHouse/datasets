-- The size and shape of the measurement network over a decade.
SELECT snapshot_date,
       countIf(status_name = 'Connected') AS connected,
       countIf(is_anchor) AS anchors,
       uniqExact(country_code) AS countries,
       uniqExact(asn_v4) AS ases
FROM atlas_probes
WHERE toDayOfMonth(snapshot_date) = 1
GROUP BY snapshot_date ORDER BY snapshot_date
FORMAT Chart
SETTINGS chart_y = 'connected, anchors';
