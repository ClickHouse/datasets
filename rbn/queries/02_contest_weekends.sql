-- The contest calendar, found in the data rather than looked up. The busiest days of every year
-- are CQ WW (late October SSB, late November CW), ARRL DX, and the WPX weekends - each of them
-- several times a normal day's traffic.
SELECT toDate(time) AS day, count() AS spots, uniqExact(tx_call) AS stations
FROM rbn_spots
WHERE time >= '2024-01-01' AND time < '2025-01-01'
GROUP BY day
ORDER BY spots DESC
FORMAT Chart
SETTINGS chart_y = 'spots';
