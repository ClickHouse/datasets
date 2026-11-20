-- What ships are doing, from the navigation status field of the position report. The codes are
-- set by the crew, not derived, so "undefined" (15) is common and the under-way/moored split is
-- only as good as the bridge's discipline about updating it.
SELECT nav_status,
       multiIf(nav_status = 0, 'under way using engine', nav_status = 1, 'at anchor',
               nav_status = 2, 'not under command', nav_status = 3, 'restricted manoeuvrability',
               nav_status = 4, 'constrained by draught', nav_status = 5, 'moored',
               nav_status = 6, 'aground', nav_status = 7, 'engaged in fishing',
               nav_status = 8, 'under way sailing', nav_status = 15, 'undefined', 'other') AS status,
       count() AS messages,
       uniq(mmsi) AS vessels
FROM ais_positions
GROUP BY nav_status
ORDER BY messages DESC;
