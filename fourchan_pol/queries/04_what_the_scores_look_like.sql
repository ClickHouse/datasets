-- The distribution of Perspective's seven scores, so that a threshold can be chosen with the
-- shape in front of you rather than guessed.
--
-- `toxicity` is not a hump, it is a slope and a shelf: 22% of posts sit under 0.1, the count
-- falls away to a minimum around 0.5, and then it climbs again to a second mass at the top -
-- 19.3% of scored posts are above 0.8. The mean of 0.406 is therefore between two populations
-- rather than describing either, and a threshold anywhere in the middle is a choice about how
-- much of the upper mass to take.
--
-- `spam` is the odd one out and is nearly useless on this board: almost everything scores low,
-- because Perspective's notion of spam was trained on comment sections rather than on an
-- imageboard where the same image macro is posted four hundred times a day.
--
-- The NULL row is the 2% of posts with an image and no comment, which were never scored. They
-- are NULL rather than zero on purpose; counting them as zero is the commonest way to get a
-- wrong average out of this dataset.
SELECT multiIf(toxicity IS NULL, 'no comment',
               concat(toString(round(floor(toxicity * 10) / 10, 1)), ' - ',
                      toString(round(floor(toxicity * 10) / 10 + 0.1, 1)))) AS toxicity_bucket,
       count() AS posts,
       round(100 * count() / (SELECT count() FROM fourchan_pol_posts), 2) AS pct,
       round(avg(severe_toxicity), 3) AS severe,
       round(avg(inflammatory), 3) AS inflammatory,
       round(avg(profanity), 3) AS profanity,
       round(avg(insult), 3) AS insult,
       round(avg(obscene), 3) AS obscene,
       round(avg(spam), 3) AS spam
FROM fourchan_pol_posts
GROUP BY toxicity_bucket
ORDER BY toxicity_bucket;
