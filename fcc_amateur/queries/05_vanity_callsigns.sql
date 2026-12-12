-- The vanity callsign programme: a license in radio_service 'HV' chose its callsign. Joining the
-- previous callsign shows what people gave up to get it.
SELECT toYear(grant_date) AS year, count() AS vanity_grants,
       countIf(previous_callsign != '') AS had_a_previous_call
FROM fcc_amateur_licenses
WHERE radio_service = 'HV' AND grant_date IS NOT NULL
GROUP BY year
ORDER BY year
FORMAT Chart;
