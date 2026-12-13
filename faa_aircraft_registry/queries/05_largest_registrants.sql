-- The organisations with the most aircraft registered in their name. Airlines and drone
-- operators, as expected, and trust companies: a foreign owner cannot register an aircraft in the
-- US directly, so a bank holds the title as trustee - Bank of Utah and Wilmington Trust each sit
-- on the register as owners of large fleets that belong to someone else.
--
-- Organisations only; individuals are left out, and so are the registrations whose owner had the
-- name withheld under 49 U.S.C. 44114(b), which are blank.
SELECT
    registrant_name,
    any(registrant_type) AS type,
    count() AS aircraft,
    countIf(aircraft_type = 'Fixed wing multi engine') AS multi_engine,
    countIf(aircraft_type = 'Rotorcraft') AS rotorcraft,
    countIf(aircraft_type = 'Hybrid lift') AS hybrid_lift,
    any(state) AS state
FROM faa_aircraft
WHERE registrant_type NOT IN ('Individual', 'Co-Owned', 'Non-Citizen Co-Owned') AND registrant_name != ''
GROUP BY registrant_name
ORDER BY aircraft DESC
LIMIT 1000;
