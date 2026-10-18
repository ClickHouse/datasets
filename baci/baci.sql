-- BACI: reconciled bilateral trade, every country pair and every product, 1995 onwards.
--
-- 258.6 million flows of (year, exporter, importer, HS6 product, value, quantity). CEPII builds
-- it from UN Comtrade and does the thing that makes it worth using: RECONCILES THE TWO SIDES OF
-- EVERY FLOW. France's record of what it sold to Spain and Spain's record of what it bought from
-- France disagree - on value, on tonnage, sometimes on whether the trade happened - because one
-- is FOB and the other CIF, because they are filed in different months, and because countries
-- differ in how hard they try. BACI estimates CIF/FOB margins, weighs each reporter by how
-- reliable it has proved, and publishes one number per flow. That is the whole point: Comtrade is
-- the raw source and is free, but it gives you two contradictory numbers and leaves you to pick.
--
--     -- What China sold the world in 2023, by product, top ten.
--     SELECT p.description, round(sum(b.value) / 1e6, 1) AS billion_usd
--     FROM datasets.baci AS b
--     INNER JOIN datasets.baci_products AS p ON p.product = b.product AND p.hs = b.hs
--     WHERE b.hs = 'HS92' AND b.year = 2023 AND b.exporter = 156
--     GROUP BY p.description ORDER BY billion_usd DESC LIMIT 10
--
-- VALUES ARE THOUSANDS OF US DOLLARS, NOT DOLLARS. A flow of 1.25 is $1,250. This is CEPII's
-- unit and it is kept, because changing it would make every published figure computed from BACI
-- disagree with this table by a factor of a thousand. Quantities are metric tons.
--
-- QUANTITY IS MISSING FOR ABOUT 2.5% OF FLOWS AND THAT IS NOT ZERO. The value is always known -
-- a customs declaration has a price - but the tonnage is often not reported, and 275,073 of
-- 2020's 10.6 million flows have none. Nullable, so that avg(quantity) and sum(quantity) skip
-- them rather than averaging in zeroes, and so that unit values (value/quantity) are null rather
-- than infinite.
--
-- THE PRODUCT CODE IS A STRING BECAUSE OF ITS LEADING ZERO. 347 of the 5,022 HS6 codes begin
-- with 0 - chapter 01 is live animals, 09 is coffee and spice - and read as a number '010111'
-- becomes 10111, which matches no product in baci_products and silently drops every live horse
-- from the analysis.
--
-- ONE NOMENCLATURE, HS92. CEPII publishes the same trade seven times, once per Harmonized System
-- revision (HS92, HS96, HS02, HS07, HS12, HS17, HS22), because the HS is renumbered every five
-- years or so. They are not seven datasets - they are one dataset in seven classifications, and
-- summing across them would count world trade seven times. HS92 is loaded because it is the only
-- one that spans the whole 1995-2023 period in a single consistent nomenclature, which is what a
-- long panel needs. The `hs` column exists so another revision can be appended later without
-- recreating the table; today it is 'HS92' on every row, and the monitor asserts that a query
-- which does not filter on it cannot silently double-count.
ATTACH TABLE datasets.baci UUID '18bff7fc-c8d3-5343-ab0e-3ec884b56867'
(
    hs LowCardinality(String),                  -- 'HS92'; see above before adding another
    year UInt16,                                -- 1995..2023
    -- UN M49 numeric country codes, not ISO alpha. 156 is China, 842 is the USA. Join
    -- baci_countries for names and ISO codes; CEPII also mints codes of its own for territories
    -- M49 does not separate, which is why this is not simply the M49 list.
    exporter UInt16,
    importer UInt16,
    product LowCardinality(String),             -- HS6, six characters, leading zeros intact
    value Float64,                              -- THOUSANDS of current US dollars
    quantity Nullable(Float64)                  -- metric tons; NULL where not reported
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- This is also the source's own key order (t, i, j, k) and the order its files are already sorted
-- in, so a year inserts sequentially and compresses as well as it can.
ORDER BY (hs, year, exporter, importer, product)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
