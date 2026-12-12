-- The nine series, and how far back each reaches.
--
-- The Commons goes back furthest because TheyWorkForYou's XML was built from the bound volumes; the
-- devolved chambers start when they were created, and the written-answer series when
-- Parliament began publishing them in a form anyone could parse.
SELECT chamber,
       count() AS speeches,
       uniqExact(date) AS sitting_days,
       min(date) AS first,
       max(date) AS last,
       round(avg(length(text))) AS mean_characters
FROM hansard_speeches
GROUP BY chamber
ORDER BY speeches DESC;
