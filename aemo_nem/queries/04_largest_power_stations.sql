-- The power stations that generated the most in October 2026, in gigawatt hours.
SELECT stationname,
       any(state) AS state,
       round(sum(scadavalue) / 12 / 1000, 1) AS gwh
FROM aemo_dispatch_unit_scada AS s
INNER JOIN (SELECT duid, argMax(stationid, start_date) AS stationid FROM aemo_dudetailsummary GROUP BY duid) AS d ON d.duid = s.duid
INNER JOIN (SELECT stationid, any(stationname) AS stationname, any(state) AS state FROM aemo_station FINAL GROUP BY stationid) AS p ON p.stationid = d.stationid
WHERE settlementdate > '2026-10-01 00:00:00' AND settlementdate <= '2026-11-01 00:00:00' AND scadavalue > 0
GROUP BY stationname
ORDER BY gwh DESC
LIMIT 1000;
