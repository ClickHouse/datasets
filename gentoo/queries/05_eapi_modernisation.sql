-- How far the tree has got with the current ebuild API.
--
-- EAPI is the version of the ebuild format itself, and Gentoo deprecates old ones on a long
-- cycle: 8 is current, 9 is arriving, 7 is on its way out. Because an ebuild declares its
-- own EAPI and nothing inherits it, this is the one field in the tree that is complete, and
-- so the one that can be counted without caveats.
--
-- Grouped by category, so what shows is which corners nobody has been through lately. A
-- category still largely on 7 is usually one whose packages are stable, unexciting, and
-- maintained by whoever has time.
SELECT category,
       count() AS ebuilds,
       countIf(eapi = '9') AS eapi_9,
       countIf(eapi = '8') AS eapi_8,
       countIf(eapi = '7') AS eapi_7,
       countIf(eapi NOT IN ('7', '8', '9')) AS older,
       round(100 * countIf(eapi IN ('8', '9')) / count(), 1) AS pct_current
FROM gentoo_ebuilds
GROUP BY category
HAVING ebuilds >= 100
ORDER BY pct_current ASC, ebuilds DESC
LIMIT 1000;
