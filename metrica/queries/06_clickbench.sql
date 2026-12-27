-- Regions by number of users, with their ad clicks and screen width: query 10 of ClickBench.
SELECT RegionID, sum(AdvEngineID), count() AS c, avg(ResolutionWidth), uniqExact(UserID)
FROM metrica_hits_compatible GROUP BY RegionID ORDER BY c DESC LIMIT 1000;
