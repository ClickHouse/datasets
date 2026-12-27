-- The share of five-minute intervals in which generators paid to generate, by year and region.
SELECT toYear(settlementdate) AS year,
       round(100 * avgIf(rrp < 0, regionid = 'QLD1'), 1) AS queensland,
       round(100 * avgIf(rrp < 0, regionid = 'NSW1'), 1) AS new_south_wales,
       round(100 * avgIf(rrp < 0, regionid = 'VIC1'), 1) AS victoria,
       round(100 * avgIf(rrp < 0, regionid = 'SA1'), 1) AS south_australia,
       round(100 * avgIf(rrp < 0, regionid = 'TAS1'), 1) AS tasmania
FROM aemo_dispatchprice
WHERE intervention = 0
GROUP BY year
ORDER BY year;
