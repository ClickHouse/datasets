-- The two corpora side by side: how many stories, how long, and who wrote them.
SELECT * FROM
(
    SELECT 'tinystories (V1)' AS corpus, source, count() AS stories,
           round(avg(length(story))) AS avg_chars,
           round(avg(length(splitByChar(' ', story)))) AS avg_words
    FROM tinystories GROUP BY source
    UNION ALL
    SELECT 'tinystories_v2 (GPT-4)', split, count(),
           round(avg(length(story))), round(avg(length(splitByChar(' ', story))))
    FROM tinystories_v2 GROUP BY split
)
ORDER BY corpus, stories DESC;
