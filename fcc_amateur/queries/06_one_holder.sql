-- Every licence one holder has ever had. frn is the FCC Registration Number: an opaque, stable
-- per-licensee id, and the only thing that links two callsigns to the same person without a name.
SELECT l.callsign, l.status, l.operator_class, l.grant_date, l.expired_date, l.state
FROM fcc_amateur_licenses AS l
WHERE l.frn = (SELECT frn FROM fcc_amateur_licenses WHERE callsign = 'W1AW' AND frn != '' LIMIT 1)
ORDER BY l.grant_date;
