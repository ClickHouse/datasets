-- What is here: active series by type and original language.
--
-- Merge stubs (state = 'merged') are 46% of the table and are left out; they are records folded
-- into another series, kept so that old ids still resolve.
SELECT
    type,
    original_language,
    count() AS series,
    countIf(status = 'releasing') AS releasing,
    countIf(is_licensed) AS licensed_in_english,
    countIf(has_anime) AS with_anime,
    round(avg(rating), 1) AS avg_rating
FROM mangabaka_series
WHERE state = 'active'
GROUP BY type, original_language
HAVING series >= 500
ORDER BY series DESC;
