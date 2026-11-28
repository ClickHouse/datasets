-- The rise of East Asian fandoms. For each year, the share of works tagged with a fandom whose
-- canonical name is written partly in Japanese, Korean or Chinese script.
--
-- AO3 names fandoms of works from those languages with the original title first:
-- "僕のヒーローアカデミア | Boku no Hero Academia | My Hero Academia". The release does not say
-- which fandoms are anime or manga - the fandom-to-media mapping was not part of it - so script
-- is the closest honest proxy: Japanese (kana) is mostly anime, manga and games, Korean mostly
-- K-pop and manhwa, Chinese mostly danmei novels, their dramas and donghua. A title written only
-- in romaji, like "Haikyuu!!" or "Naruto", is not counted.
WITH script AS
(
    SELECT
        t.id AS tag_id,
        multiIf(match(c.name, '[\\p{Hiragana}\\p{Katakana}]'), 'japanese',
                match(c.name, '\\p{Hangul}'), 'korean',
                match(c.name, '\\p{Han}'), 'chinese', '') AS s
    FROM ao3_tags AS t
    INNER JOIN ao3_tags AS c ON c.id = if(t.merger_id IS NULL, t.id, assumeNotNull(t.merger_id))
    WHERE t.type = 'Fandom'
)
SELECT
    toYear(w.creation_date) AS year,
    uniqExact(w.work_number) AS works,
    round(uniqExactIf(w.work_number, s.s = 'japanese') / works, 3) AS japanese,
    round(uniqExactIf(w.work_number, s.s = 'korean') / works, 3) AS korean,
    round(uniqExactIf(w.work_number, s.s = 'chinese') / works, 3) AS chinese
FROM ao3_works AS w
ARRAY JOIN w.tags AS tag
INNER JOIN script AS s ON s.tag_id = tag
WHERE year >= 2009
GROUP BY year
ORDER BY year;
