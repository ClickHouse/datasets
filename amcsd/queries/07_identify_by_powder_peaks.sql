-- Phase identification the way a diffractometer's software does it, in one query: which minerals
-- have strong lines at the d-spacings of quartz's two strongest peaks (3.343 and 4.257 angstrom)?
-- Ranked by RIR, the reference intensity ratio that converts peak heights into weight fractions.
SELECT name, amcsd_id, rir, length(two_theta) AS peaks
FROM datasets.amcsd_powder_patterns
WHERE arrayExists((d, i) -> abs(d - 3.343) < 0.01 AND i > 50, d_spacing, intensity)
  AND arrayExists((d, i) -> abs(d - 4.257) < 0.01 AND i > 10, d_spacing, intensity)
ORDER BY rir DESC NULLS LAST
LIMIT 1000
