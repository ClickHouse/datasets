-- Where sequences start. Most are indexed from 1 and a great many from 0, but the offset is a
-- property of the sequence rather than a convention - and a few start negative, which is why the
-- index column is signed and why it is taken from the entry rather than from the row's position.
SELECT offset_first AS starts_at,
       count() AS sequences,
       round(100 * count() / (SELECT count() FROM oeis_sequences), 2) AS pct
FROM oeis_sequences
GROUP BY starts_at
ORDER BY sequences DESC
LIMIT 20;
