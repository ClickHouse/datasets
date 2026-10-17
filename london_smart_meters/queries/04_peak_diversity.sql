-- Coincidence factor: how much smaller the peak of the sum is than the sum of the peaks.
--
-- Every household peaks at some point - a kettle, an oven, a shower - but they do not all peak at
-- the same moment, so a street needs far less capacity than its houses would suggest. This is the
-- number that decides how thick a cable has to be, measured rather than assumed.
SELECT count() AS households,
       round(sum(own_peak), 1) AS sum_of_peaks_kwh,
       round(max(total), 1) AS peak_of_sum_kwh,
       round(max(total) / sum(own_peak), 3) AS coincidence_factor
FROM (
    SELECT household, max(kwh) AS own_peak FROM london_smart_meters
    WHERE kwh IS NOT NULL AND toYear(time) = 2013 GROUP BY household
) AS per_household
CROSS JOIN (
    SELECT max(half_hour_total) AS total FROM (
        SELECT time, sum(kwh) AS half_hour_total FROM london_smart_meters
        WHERE kwh IS NOT NULL AND toYear(time) = 2013 GROUP BY time)
) AS system;
