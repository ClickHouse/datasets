-- The share of classified messages that the authors' classifier calls conspiracy content, by week.
--
-- Only the messages it judged are counted. is_conspiracy is NULL for more than half of the archive: for
-- every forwarded message, and for those that are only a picture, a voice or a few words.
SELECT
    toStartOfWeek(posting_date, 1) AS week,
    round(100 * countIf(is_conspiracy) / countIf(is_conspiracy IS NOT NULL), 2) AS percent_conspiracy
FROM schwurbelarchiv
WHERE NOT is_duplicate AND posting_date >= '2020-01-01' AND posting_date < '2022-03-01'
GROUP BY week
ORDER BY week
FORMAT Chart;
