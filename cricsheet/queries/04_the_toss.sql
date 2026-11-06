-- Does winning the toss win the match? A question with a real literature, and the answer is
-- "barely, and it depends on the format".
SELECT match_type,
       count() AS decided_matches,
       countIf(toss_winner = winner) AS toss_winner_won,
       round(100 * countIf(toss_winner = winner) / count(), 1) AS pct
FROM cricsheet_matches
WHERE winner != '' AND toss_winner != ''
GROUP BY match_type
ORDER BY decided_matches DESC;
