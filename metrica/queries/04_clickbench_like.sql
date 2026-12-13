-- A ClickBench-style query on the 100 M row table: top URLs by hits for one counter.
SELECT URL, count() AS c FROM metrica_hits_100m WHERE CounterID = 62 AND EventDate >= '2013-07-01' AND EventDate <= '2013-07-31' AND DontCountHits = 0 AND Refresh = 0 AND URL != '' GROUP BY URL ORDER BY c DESC LIMIT 1000;
