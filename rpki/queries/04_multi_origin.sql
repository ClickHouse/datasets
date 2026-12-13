-- Prefixes authorised for more than one origin AS on the same day. Legitimate for anycast and
-- multi-homing, and worth a look when it is neither.
SELECT prefix, groupUniqArray(asn) AS origins, count() AS roas
FROM rpki_roas
WHERE snapshot_date = (SELECT max(snapshot_date) FROM rpki_roas)
  AND tal IN ('afrinic','apnic','arin','lacnic','ripencc')
GROUP BY prefix HAVING length(origins) > 3
ORDER BY length(origins) DESC LIMIT 1000;
