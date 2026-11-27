-- How OONI grew from a research prototype into a global network of volunteers. Measurements, the
-- countries and networks they came from, and the share from mobile apps, year by year. The jump
-- in 2021-2022 is OONI Probe's unattended mode on Android and the desktop apps testing in the
-- background. Platform comes from OONI's export and is unknown on rows taken from the API, which
-- is why the mobile share stops in 2025.
SELECT
    toYear(measurement_start_time) AS year,
    formatReadableQuantity(count()) AS measurements,
    uniqExact(probe_cc) AS countries,
    uniqExact(probe_asn) AS networks,
    round(100 * countIf(platform IN ('android', 'ios')) / countIf(source = 'export'), 1) AS mobile_pct,
    bar(count(), 0, 800000000, 30) AS chart
FROM ooni_fastpath
GROUP BY year
ORDER BY year;
