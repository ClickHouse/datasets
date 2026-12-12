-- The Gutenberg-Richter law: the count of events falls off by roughly a factor of ten for each unit of
-- magnitude, so log10(count) against magnitude is close to a straight line.
SELECT
    round(mag, 1) AS magnitude,
    count() AS events,
    round(log10(count()), 2) AS log10_events
FROM usgs_earthquakes
WHERE type = 'earthquake' AND mag >= 2 AND time >= '2000-01-01'
GROUP BY magnitude
ORDER BY magnitude
FORMAT Chart
SETTINGS chart_y = 'log10_events', chart_type = 'bar';
