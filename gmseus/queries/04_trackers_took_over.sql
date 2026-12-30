-- How panels are mounted: the share of each year's capacity on trackers that follow the sun.
-- Only arrays whose rows were detected have a known mount, so the shares are of those.
SELECT makeDate(install_year, 1, 1) AS year,
       mount,
       100 * sum(capacity_mw_dc) / sum(sum(capacity_mw_dc)) OVER (PARTITION BY install_year) AS percent_of_capacity
FROM gmseus_arrays
WHERE install_year BETWEEN 2008 AND 2025 AND mount IN ('fixed_axis', 'single_axis', 'dual_axis')
GROUP BY install_year, mount
ORDER BY year, mount
FORMAT Chart;
