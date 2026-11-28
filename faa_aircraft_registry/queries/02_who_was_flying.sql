-- Who owned the US-registered aircraft that were actually flying on one day: the adsb dataset's
-- positions joined to the register on the Mode S address. The register says who owns the fleet;
-- this says who uses it, and the two are not the same. On 2026-11-18 a fifth of the aircraft
-- owned by corporations were seen in the air, and one in forty of those owned by individuals -
-- the largest group on the register and the smallest share of the traffic.
--
-- planes_sample100 is a 1% sample of position reports, but an aircraft in the air sends
-- thousands of them a day, so the sample still sees nearly every aircraft that flew. `icao` and
-- `icao24` are both six lower-case hex digits. Pick a day the adsb dataset has loaded.
WITH flying AS
(
    SELECT DISTINCT icao FROM planes_sample100
    WHERE date = '2026-11-18' AND icao BETWEEN 'a00001' AND 'adf7c7'
)
SELECT
    a.registrant_type,
    count() AS flying,
    (SELECT count() FROM faa_aircraft AS r WHERE r.registrant_type = a.registrant_type) AS registered,
    round(flying / registered, 3) AS share_flying
FROM flying AS f
JOIN faa_aircraft AS a ON a.icao24 = f.icao
GROUP BY a.registrant_type
ORDER BY flying DESC;
