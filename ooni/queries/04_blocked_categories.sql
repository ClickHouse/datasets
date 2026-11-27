-- What kind of website gets blocked, and where. Joining the measurements to the Citizen Lab test
-- lists gives every tested URL a category - news, human rights, LGBTQ+, circumvention tools - and
-- the confirmed blocks of the last two years show each country's priorities. A URL in both the
-- global list and a country's own list is counted once, under the category the country's list
-- gives it.
WITH categories AS (
    SELECT url, argMax(category_code, list != 'global') AS category, any(category_description) AS description
    FROM ooni_test_lists
    GROUP BY url)
SELECT
    probe_cc,
    c.description AS category,
    uniqExact(f.input) AS blocked_urls,
    count() AS confirmed_measurements
FROM ooni_fastpath AS f
INNER JOIN categories AS c ON c.url = f.input
WHERE f.test_name = 'web_connectivity' AND f.confirmed
  AND f.measurement_start_time >= now() - INTERVAL 2 YEAR
GROUP BY probe_cc, category
ORDER BY probe_cc, blocked_urls DESC
LIMIT 3 BY probe_cc;
