-- Two and a third centuries of American legislation, by the decade.
--
-- Congress passes far fewer laws than it used to and each one is many times longer. In the
-- 1890s it enacted 5,564 measures averaging 3,879 characters; in the 2020s so far it has
-- enacted 1,011, averaging 58,199. Five times fewer laws, fifteen times the words.
--
-- The 1900s row is the high-water mark at 16,111, and most of those are private bills —
-- individual pension awards and claims, each a paragraph, which Congress handled one at a
-- time until the administrative agencies took the work over. Watch `median_chars` rather
-- than the mean for the shape of a typical law: it barely moves until the 1960s and then
-- triples.
--
-- `longest_kb` is the omnibus arriving. Nothing before 1930 passes a megabyte; the 2020s
-- have a six-megabyte law in them.
SELECT intDiv(toYear(approved_date), 10) * 10 AS decade,
       count() AS laws,
       round(avg(length(text))) AS mean_chars,
       round(quantile(0.5)(length(text))) AS median_chars,
       round(max(length(text)) / 1024) AS longest_kb
FROM govinfo_statutes
WHERE approved_date IS NOT NULL
  AND approved_date BETWEEN '1789-01-01' AND today()
  AND law_type IN ('Public Law', 'Chapter')
GROUP BY decade
ORDER BY decade;
