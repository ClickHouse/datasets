-- The most prolific commenters of all time.
SELECT by, count() AS comments, min(time) AS first_comment FROM hackernews FINAL WHERE type = 'comment' AND by != '' GROUP BY by ORDER BY comments DESC LIMIT 1000;
