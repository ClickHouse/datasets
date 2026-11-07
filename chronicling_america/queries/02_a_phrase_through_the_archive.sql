-- Searching a century and a half of American local news.
--
-- There is no index on `text`, so this reads the column; that is the trade for having 20
-- million pages of newsprint in one table. The OCR is rough enough that an exact phrase
-- misses some real hits, which is a property of the source rather than of the query.
--
-- The 1918 influenza pandemic is the obvious test, and it is unmistakable: the word appears
-- on 3.5 pages in a thousand through 1917 and on 105.7 in 1918 - a thirtyfold jump in a
-- year - peaking at 108.2 in 1919. What it does not do is go away. It is still at 25 per
-- thousand in 1925, ten times the pre-war rate, which is what an event looks like when it
-- has killed enough people to stay in the paper for a decade.
SELECT toYear(date) AS year,
       count() AS pages,
       countIf(positionCaseInsensitive(text, 'influenza') > 0) AS pages_mentioning,
       round(1000.0 * countIf(positionCaseInsensitive(text, 'influenza') > 0) / count(), 2) AS per_thousand_pages
FROM chronicling_america_pages
WHERE date BETWEEN '1910-01-01' AND '1925-12-31'
GROUP BY year
ORDER BY year;
