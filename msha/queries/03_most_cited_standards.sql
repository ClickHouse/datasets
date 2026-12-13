-- The safety rules mines break most: the CFR standards cited most often since 2000, and how
-- often each is written up as significant and substantial (S&S - reasonably likely to cause a
-- serious injury). Part 75 is underground coal, Part 56 surface metal/non-metal, Part 77 surface
-- coal. 75.400, accumulations of combustible coal dust, is the explosion hazard behind Upper Big
-- Branch.
SELECT
    part_section AS cfr_standard,
    count() AS citations,
    round(100 * countIf(sig_sub = 'Y') / count(), 1) AS pct_significant_substantial,
    uniqExact(mine_id) AS mines,
    any(coal_metal_ind) AS sector
FROM datasets.msha_violations
WHERE part_section != ''
GROUP BY cfr_standard
ORDER BY citations DESC
LIMIT 1000
