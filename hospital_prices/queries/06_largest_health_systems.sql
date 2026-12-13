-- Which websites publish for the most hospitals.
--
-- A health system usually lists all of its hospitals in one cms-hpt.txt on one domain; this
-- counts locations and distinct files per domain in the latest crawl, which is roughly a ranking
-- of the largest hospital systems that publish in the standard way.
SELECT
    domain,
    count() AS locations,
    uniqExact(mrf_url) AS files,
    any(location_name) AS example_location
FROM hospital_prices_locations
WHERE run_date = (SELECT max(run_date) FROM hospital_prices_locations)
GROUP BY domain
ORDER BY locations DESC
LIMIT 1000;
