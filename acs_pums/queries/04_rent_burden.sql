-- Rent burden: the share of renting households paying more than 30% of their income in rent,
-- which is the threshold American housing policy calls "cost burdened".
--
-- Weighted with WGTP, because this counts housing units rather than people.
SELECT h.state,
       round(100 * sumIf(h.WGTP, h.GRPIP >= 30) / sum(h.WGTP), 1) AS pct_cost_burdened,
       round(100 * sumIf(h.WGTP, h.GRPIP >= 50) / sum(h.WGTP), 1) AS pct_severely_burdened,
       round(quantileExactWeighted(0.5)(h.GRNTP, h.WGTP)) AS median_gross_rent,
       formatReadableQuantity(sum(h.WGTP)) AS renting_households
FROM acs_pums_household h
WHERE h.vintage = 2024 AND h.period = '1-Year' AND h.TEN = '3' AND h.HINCP > 0
GROUP BY h.state
ORDER BY pct_cost_burdened DESC;
