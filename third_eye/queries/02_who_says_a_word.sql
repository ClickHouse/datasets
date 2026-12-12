-- Screen time of a word, per channel per month: seconds of raw chyron containing it. `duration` is
-- how long each reading held, so summing it measures air time rather than counting OCR frames.
-- Change the word; matching is case-insensitive and on whole words.
SELECT
    toStartOfMonth(time) AS month,
    channel,
    round(sum(duration) / 3600, 1) AS hours_on_screen
FROM third_eye_chyrons
WHERE match(text, '(?i)\\bIMMIGRA')
GROUP BY month, channel
ORDER BY month, channel
FORMAT Chart;
