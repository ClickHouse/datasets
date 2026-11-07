-- What the National Archives will not show you, and which agencies it belongs to.
--
-- Most of the catalogue is open. The restricted part is concentrated: personnel files,
-- grand jury material, intelligence, and anything still inside a statutory period. The
-- status is on the description rather than on the document, so a single restricted series
-- can account for millions of rows.
SELECT access_restriction,
       count() AS descriptions,
       round(100 * count() / sum(count()) OVER (), 2) AS pct,
       topK(3)(record_group_title) AS mostly_from
FROM nara_descriptions
WHERE access_restriction != ''
GROUP BY access_restriction
ORDER BY descriptions DESC;
