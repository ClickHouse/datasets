-- What the Commons talked about, decade by decade, measured by one word at a time.
--
-- The share of speeches mentioning a word is a better measure than the raw count, because
-- the volume of parliamentary business is not constant: the Commons of the 1920s sat longer
-- and spoke more often than the Commons of the 2010s.
--
-- "Empire" and "colonies" fall away; "Europe" rises and then becomes the whole argument;
-- "climate" barely exists before the 1990s.
SELECT intDiv(toYear(date), 10) * 10 AS decade,
       count() AS speeches,
       round(100 * countIf(positionCaseInsensitive(text, 'empire') > 0) / count(), 3) AS pct_empire,
       round(100 * countIf(positionCaseInsensitive(text, 'europe') > 0) / count(), 3) AS pct_europe,
       round(100 * countIf(positionCaseInsensitive(text, 'climate') > 0) / count(), 3) AS pct_climate,
       round(100 * countIf(positionCaseInsensitive(text, 'unemployment') > 0) / count(), 3) AS pct_unemployment
FROM hansard_speeches
WHERE chamber = 'commons'
GROUP BY decade
ORDER BY decade;
