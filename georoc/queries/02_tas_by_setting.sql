-- Volcanic rocks on the TAS diagram, setting by setting
-- Total alkalis (Na2O + K2O) against silica is how volcanic rocks are named. Ocean islands and
-- continental rifts are alkaline (high Na2O + K2O for their SiO2); arcs at convergent margins run
-- from basalt to rhyolite along the subalkaline series; flood basalts barely leave the basalt
-- field. Whole-rock analyses of volcanic rocks only, with all three oxides reported.
SELECT tectonic_setting,
       count() AS rocks,
       round(median(sio2), 1) AS median_sio2,
       round(median(na2o + k2o), 2) AS median_alkalis,
       round(countIf(sio2 < 52) / count(), 2) AS basaltic,
       round(countIf(sio2 >= 63) / count(), 2) AS dacite_rhyolite,
       round(countIf(na2o + k2o > 0.37 * sio2 - 14.4) / count(), 2) AS alkaline
FROM georoc_samples
WHERE material = 'WR' AND rock_type = 'VOL'
  AND sio2 BETWEEN 35 AND 80 AND na2o IS NOT NULL AND k2o IS NOT NULL
GROUP BY tectonic_setting
HAVING rocks >= 1000
ORDER BY median_alkalis DESC;
