-- Postcodes per LSOA against the deprivation rank of that LSOA. Rank 1 is the most deprived of
-- England's ~33,000 LSOAs, so band 1 here is the most deprived 3,300 of them. The last band is a partial one - there are about 32,844 LSOAs, not a round multiple.
--
-- imd_rank_2025 and imd_rank_2020 are separate vintages built on different methodologies and
-- different LSOA boundaries. They are not a time series, which is why both are kept as distinct
-- columns rather than one column with a year beside it.
--
-- The rural/urban codes are not the same in every nation. England and Wales use letters -
-- 'UN1' and 'UF1' are urban, 'RSN1', 'RLN1', 'RSF1', 'RLF1' rural - while Scotland uses a
-- numeric scheme in the same column. Testing for a leading 'U' therefore measures England and
-- Wales only, which is also the extent of the English IMD this is grouped by.
SELECT intDiv(imd_rank_2025, 3300) + 1 AS band_most_deprived_first,
       count() AS postcodes,
       uniqExact(lsoa_2021) AS lsoas,
       round(countIf(startsWith(rural_urban_2021, 'U')) * 100.0
             / nullIf(countIf(match(rural_urban_2021, '^[UR]')), 0), 1) AS pct_urban
FROM uk_postcodes
WHERE imd_rank_2025 > 0 AND terminated IS NULL
GROUP BY band_most_deprived_first
ORDER BY band_most_deprived_first;
