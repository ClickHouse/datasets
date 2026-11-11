-- Whether a thread gets nastier the longer it runs.
--
-- Rank every post by its position within its thread and average the toxicity at each position.
-- The answer is yes, and the size of the effect is the point: 0.372 at the first reply, 0.397
-- by the fifth, 0.408 by the tenth, 0.416 at the fiftieth, and flat after that. A rise of four
-- hundredths. Threads get worse as they run, measurably and barely.
--
-- The opening post is not the mildest thing in the thread - it scores 0.381, above the first
-- reply - which is what you would expect of a post written to start an argument.
--
-- Part of that is selection - a thread only reaches position 200 if it was contentious enough
-- to keep people replying - so this is not evidence that a conversation degrades. It is
-- evidence that the long ones were different from the start.
SELECT position,
       count() AS posts,
       round(avg(toxicity), 4) AS mean_toxicity,
       bar(avg(toxicity), 0.3, 0.55, 40) AS profile
FROM (
    SELECT row_number() OVER (PARTITION BY thread ORDER BY no) AS position, toxicity
    FROM fourchan_pol_posts
    WHERE thread % 100 = 0 AND toxicity IS NOT NULL
)
WHERE position <= 100
GROUP BY position
ORDER BY position;
