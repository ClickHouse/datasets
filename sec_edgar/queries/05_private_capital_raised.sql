-- Private capital raised under Form D, by year and by what kind of issuer was raising it: the
-- dollar amount sold, as reported on the first notice of each offering.
--
-- Form D is filed within fifteen days of the first sale in an offering exempt from registration,
-- and amended as the offering goes on. Counting only the originals (is_amendment false) avoids
-- adding the same offering up once per amendment; it also means each offering is counted at what
-- it had sold when first reported, which understates the total. Pooled investment funds - hedge,
-- private equity and venture funds - are the bulk of the money.
SELECT
    toYear(s.filing_date) AS year,
    o.industry_group_type AS industry,
    count() AS offerings,
    round(sum(o.total_amount_sold) / 1e9, 1) AS billion_usd_sold,
    round(median(o.total_amount_sold) / 1e6, 2) AS median_million_usd
FROM sec_edgar_formd_offerings AS o
INNER JOIN sec_edgar_formd_submissions AS s USING (accession_number)
WHERE o.is_amendment = false
  AND s.filing_date >= '2010-01-01'
GROUP BY year, industry
ORDER BY year, billion_usd_sold DESC
LIMIT 5 BY year;
