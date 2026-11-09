-- What the 2020 census did to the map.
--
-- The ZCTAs were rebuilt from scratch for the 2020 census, and this is the seam: codes that
-- appeared, codes that vanished, and codes that stayed but moved. Compare across it with
-- care - a difference here is two constructions disagreeing, not a boundary that moved in
-- the world.
--
-- Within either range the changes are real and much smaller.
WITH
    (SELECT min(vintage) FROM zcta WHERE vintage >= 2020) AS after,
    (SELECT max(vintage) FROM zcta WHERE vintage < 2020) AS before
SELECT before, after,
       countIf(b = 0) AS appeared,
       countIf(a = 0) AS vanished,
       countIf(a > 0 AND b > 0) AS in_both,
       countIf(a > 0 AND b > 0 AND abs(a - b) / b > 0.1) AS land_changed_over_10pct
FROM (
    SELECT zcta,
           sumIf(land_m2, vintage = before) AS b,
           sumIf(land_m2, vintage = after)  AS a
    FROM zcta WHERE vintage IN (before, after)
    GROUP BY zcta
);
