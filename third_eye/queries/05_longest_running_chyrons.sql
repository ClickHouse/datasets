-- The chyrons that stayed up longest in a day: the same exact text, summed over a channel's day.
-- Exact-text grouping is crude on OCR - one misread letter makes a new chyron - so this finds the
-- cleanly rendered ones, which is most of the long-running banners.
SELECT
    toDate(time) AS day,
    channel,
    text,
    round(sum(duration) / 60) AS minutes,
    min(time) AS first_seen
FROM third_eye_chyrons
WHERE time >= '2024-11-05 00:00:00' AND time < '2024-11-08 00:00:00'
  AND lengthUTF8(text) >= 15
GROUP BY day, channel, text
ORDER BY minutes DESC
LIMIT 3 BY day, channel
LIMIT 1000;
