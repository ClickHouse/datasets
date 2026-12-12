-- How far ahead the nights get taken, from one calendar. A snapshot records the next year of every
-- listing's calendar, so the share of nights already unavailable at each distance from the snapshot
-- date is the shape of demand: high for the coming week, falling off over the following months.
--
-- Unavailable means booked or blocked by the host; the source cannot tell them apart, which is
-- why the far end of the year never reaches zero. Lisbon's newest snapshot, in weeks ahead.
WITH (SELECT max(snapshot_date) FROM inside_airbnb_calendar WHERE area = 'portugal/lisbon/lisbon') AS snap
SELECT
    intDiv(date - snapshot_date, 7) AS weeks_ahead,
    count() AS nights,
    round(100 * countIf(NOT available) / nights, 1) AS pct_unavailable
FROM inside_airbnb_calendar
WHERE area = 'portugal/lisbon/lisbon' AND snapshot_date = snap
GROUP BY weeks_ahead
ORDER BY weeks_ahead
FORMAT Chart
SETTINGS chart_y = 'pct_unavailable';
