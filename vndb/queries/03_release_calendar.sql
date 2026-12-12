-- Releases per year and platform, Windows against everything else.
--
-- `released` is an integer, YYYYMMDD, and VNDB writes what it does not know as 99: 20240399 is
-- "March 2024, day unknown", 20249999 "some time in 2024", and 99999999 "to be announced".
-- Integer division by 10000 gives the year in every case but the last, which the WHERE drops
-- along with announced dates still in the future.
SELECT
    intDiv(r.released, 10000) AS year,
    uniqExact(r.id) AS releases,
    countIf(p.platform = 'win') AS windows,
    countIf(p.platform IN ('ps1', 'ps2', 'ps3', 'ps4', 'ps5', 'psp', 'psv')) AS playstation,
    countIf(p.platform IN ('nes', 'sfc', 'gba', 'gbc', 'nds', 'n3d', 'wii', 'wiu', 'swi', 'sw2')) AS nintendo,
    countIf(p.platform IN ('ios', 'and', 'mob')) AS mobile,
    countIf(p.platform = 'web') AS web
FROM vndb_releases AS r
INNER JOIN vndb_releases_platforms AS p ON p.id = r.id
WHERE r.released BETWEEN 19800000 AND toYYYYMMDD(today())
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'windows, playstation, nintendo, mobile, web';
