-- Other identifiers of LEI holders, from the mapping files GLEIF publishes beside the golden
-- copy: the ISINs of securities an entity issued (ANNA, daily), its SWIFT BICs (monthly), the
-- market identifier codes of trading venues it operates (SWIFT, monthly), and its OpenCorporates
-- company id (every two weeks).
--
--     SELECT l.legal_name FROM datasets.gleif_lei_mappings AS m
--     JOIN datasets.gleif_lei AS l USING (lei)
--     WHERE m.scheme = 'ISIN' AND m.identifier = 'US0378331005'
--
-- ISIN and OpenCorporates mappings: published by GLEIF, CC0 1.0. BIC and MIC mappings:
-- "SWIFT (c) and database rights. All rights reserved. This Mapping Table has been developed by
-- SWIFT. Any use of the Mapping Table, in whole or in part, is subject to the BIC/LEI Mapping
-- Table License Agreement as published with the Mapping Table available on GLEIF's website." -
-- see gleif/LICENSE-gleif.txt; file_name carries the date of each version.
ATTACH TABLE datasets.gleif_lei_mappings UUID '4f450fcf-2ea3-5d19-824d-f5466222bd79'
(
    scheme LowCardinality(String) COMMENT 'ISIN, BIC, MIC or OpenCorporates',
    identifier String COMMENT 'The ISIN, the BIC (11 characters), the MIC, or the OpenCorporates jurisdiction/number',
    lei String,
    file_name LowCardinality(String) COMMENT 'The mapping file the pair came from; its name carries its date',
    published DateTime('UTC') COMMENT 'When GLEIF uploaded that file'
)
ENGINE = MergeTree
ORDER BY (scheme, identifier, lei)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
