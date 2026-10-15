-- The signing history of one prefix, collapsed from daily snapshots into validity intervals.
SELECT asn, max_length, tal, min(snapshot_date) AS from_day, max(snapshot_date) AS to_day,
       count() AS days_seen
FROM rpki_roas
WHERE prefix_ip = toIPv6('::ffff:1.1.1.0') AND prefix_length = 24
GROUP BY asn, max_length, tal ORDER BY from_day;
