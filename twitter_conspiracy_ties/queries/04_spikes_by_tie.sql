-- What a spike is made of: ties in the week of 23 May 2022 against all other weeks.
--
-- The paper finds that weak ties carry the spikes and strong ones do not move. Percentages are of
-- all contacts through that kind of tie.
SELECT
    tie,
    round(100 * sumIf(conspiracy_count, week_start = '2022-05-23') / sumIf(conspiracy_count + other_count, week_start = '2022-05-23'), 2) AS percent_in_the_spike,
    round(100 * sumIf(conspiracy_count, week_start != '2022-05-23') / sumIf(conspiracy_count + other_count, week_start != '2022-05-23'), 2) AS percent_otherwise,
    round(percent_in_the_spike / percent_otherwise, 1) AS times,
    sumIf(conspiracy_count, week_start = '2022-05-23') AS conspiracy_contacts_in_the_spike
FROM twitter_conspiracy_ties
GROUP BY tie
ORDER BY times DESC;
