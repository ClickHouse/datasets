-- The companies authorised under MiCA to operate a trading platform.
SELECT home_country, name, commercial_name, authorised, length(countries) AS offered_in, website
FROM mica_casps FINAL
WHERE snapshot_date = (SELECT max(snapshot_date) FROM mica_casps) AND has(services, 'b')
ORDER BY authorised;
