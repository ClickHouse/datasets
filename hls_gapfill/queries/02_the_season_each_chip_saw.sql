-- The three dates are different for every chip, and that is the first thing to know about them.
--
-- The authors picked the clearest scene they could find early, mid and late in 2022, so "time
-- step 2" is not a date. Two chips' second observations can be four months apart, and the gap
-- between a chip's own first and third runs from a few weeks to most of the growing season.
--
-- A model trained on these as if they were a fixed cadence is learning something that is not
-- there; a model given dateDiff as a feature is learning something that is.
SELECT
    toMonth(image_dates[1]) AS first_month,
    count() AS chips,
    round(avg(dateDiff('day', image_dates[1], image_dates[2]))) AS avg_days_1_to_2,
    round(avg(dateDiff('day', image_dates[2], image_dates[3]))) AS avg_days_2_to_3,
    min(dateDiff('day', image_dates[1], image_dates[3])) AS shortest_span,
    max(dateDiff('day', image_dates[1], image_dates[3])) AS longest_span
FROM hls_gapfill_chips
GROUP BY first_month
ORDER BY first_month;
