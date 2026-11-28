-- The same story on four channels: what each one's chyron said, minute by minute, on the afternoon
-- of 6 January 2021 (UTC; the Capitol was breached at about 19:15 UTC). The filtered feed: at most one
-- clean chyron per channel per minute - not every minute has one - laid out side by side.
SELECT
    time,
    anyIf(text, channel = 'CNNW') AS cnn,
    anyIf(text, channel = 'FOXNEWSW') AS fox,
    anyIf(text, channel = 'MSNBCW') AS msnbc,
    anyIf(text, channel = 'BBCNEWS') AS bbc
FROM third_eye_toots
WHERE time >= '2021-01-06 19:00:00' AND time < '2021-01-06 21:00:00'
GROUP BY time
ORDER BY time;
