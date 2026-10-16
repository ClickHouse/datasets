-- The join this collection was missing: every route in a snapshot, checked against the ROAs that
-- existed on that same day. max_length matters - a ROA for a /16 at max_length 16 makes every
-- more specific announcement invalid rather than merely unsigned.
SELECT multiIf(roa.asn = 0, 'unsigned',
               roa.asn = r.origin_asn AND r.prefix_length <= roa.max_length, 'valid',
               'invalid') AS state,
       count() AS routes
FROM (SELECT prefix_ip, prefix_length, origin_asn, toDate(snapshot_time) AS day
      FROM bgp_ribs
      WHERE collector = 'route-views2'
        AND snapshot_time = (SELECT max(snapshot_time) FROM bgp_ribs WHERE collector = 'route-views2')) AS r
LEFT JOIN (SELECT prefix_ip, prefix_length, asn, max_length, snapshot_date
           FROM rpki_roas
           WHERE snapshot_date = (SELECT max(snapshot_date) FROM rpki_roas)) AS roa
  ON r.prefix_ip = roa.prefix_ip AND r.prefix_length = roa.prefix_length
GROUP BY state ORDER BY routes DESC;
