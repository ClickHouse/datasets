-- The last months of Liddell, a coal power station: average output of its four units by month.
-- Every generating unit has a DUID, and aemo_dispatch_unit_scada has its output every five minutes.
SELECT toStartOfMonth(settlementdate) AS month,
       duid,
       round(avg(scadavalue)) AS average_mw,
       round(max(scadavalue)) AS max_mw
FROM aemo_dispatch_unit_scada
WHERE duid IN ('LD01', 'LD02', 'LD03', 'LD04') AND settlementdate >= '2021-01-01'
GROUP BY month, duid
ORDER BY month, duid;
