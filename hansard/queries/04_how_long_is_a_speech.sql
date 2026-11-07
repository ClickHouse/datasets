-- Speeches have got shorter, and interventions have got more common.
--
-- The median is the number to watch: a chamber where half the contributions are under 400
-- characters is one where members are intervening on each other rather than making speeches.
-- The mean moves much less, because the long set-piece speech never went away.
SELECT intDiv(toYear(date), 10) * 10 AS decade,
       count() AS contributions,
       round(avg(length(text))) AS mean_characters,
       round(quantile(0.5)(length(text))) AS median_characters,
       round(100 * countIf(length(text) < 400) / count(), 1) AS pct_under_400_chars
FROM hansard_speeches
WHERE chamber = 'commons' AND speaker_name != ''
GROUP BY decade
ORDER BY decade;
