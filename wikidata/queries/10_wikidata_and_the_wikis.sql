-- Which Wikimedia projects Wikidata is connected to, and how much of it is connected to none.
--
-- A sitelink is what makes an interlanguage link work: `Q42` is `Douglas Adams` on enwiki and
-- `ダグラス・アダムズ` on jawiki, and each article's sidebar is built by looking up the other.
--
-- The number at the bottom is the interesting one. The large majority of Wikidata items have no
-- sitelink at all - they are the scholarly articles, genes and chemical compounds that were
-- imported as data and that no Wikipedia has ever written about. Wikidata stopped being a
-- bookkeeping layer for Wikipedia some years ago and this is where you can see it.
SELECT site,
       count() AS pages,
       countIf(notEmpty(badges)) AS assessed
FROM wikidata_sitelinks
GROUP BY site
ORDER BY pages DESC
LIMIT 25
SETTINGS max_bytes_before_external_group_by = '8G';
