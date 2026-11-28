-- Who owns American aircraft, by kind of aircraft. Individuals still hold most single-engine
-- piston planes, but the LLC has become the usual owner of anything bigger: an aircraft held in
-- a company of its own keeps its liability, and often its sales tax, away from the person who
-- flies it.
--
-- Valid registrations only (status V); the register also carries aircraft whose registration has
-- expired, been revoked or is pending cancellation.
SELECT
    aircraft_type,
    count() AS aircraft,
    round(countIf(registrant_type = 'Individual') / count(), 3) AS individual,
    round(countIf(registrant_type = 'LLC') / count(), 3) AS llc,
    round(countIf(registrant_type = 'Corporation') / count(), 3) AS corporation,
    round(countIf(registrant_type IN ('Non-Citizen Corporation', 'Non-Citizen Co-Owned')) / count(), 3) AS non_citizen,
    round(countIf(registrant_type = 'Government') / count(), 3) AS government
FROM faa_aircraft
WHERE status_code = 'V'
GROUP BY aircraft_type
ORDER BY aircraft DESC;
