-- ZIP Code Tabulation Areas: the Census Bureau's areal approximation of USPS ZIP Codes,
-- every published vintage.
--
-- From the Census Bureau's TIGER/Line shapefiles. A work of the United States government;
-- public domain.
--
-- A ZCTA IS NOT A ZIP CODE, and the difference matters for anything that has to be right.
-- A ZIP Code is a set of delivery routes, not an area: it is a property of addresses, and
-- the Postal Service does not publish it as a polygon except as a paid, non-redistributable
-- product (postalpro.usps.com/zcb, whose license forbids republishing the data or any
-- database derived from it). A ZCTA is built the other way round - the Census Bureau takes
-- census blocks and assigns each to the ZIP Code most of its addresses use - so it is an
-- approximation, it lags the Postal Service by years, and ZIP Codes that are only PO boxes
-- or a single large recipient have no ZCTA at all. For joining data to geography it is what
-- nearly everyone uses; for deciding what a parcel costs it is wrong.
--
-- Two definitions are in here and `vintage` tells them apart: 2012-2019 are the 2010 census
-- ZCTAs and 2020-2025 the 2020 ones. They were redrawn between, so a boundary that changes
-- at 2020 is the redefinition and not a real-world change.
ATTACH TABLE datasets.zcta UUID 'f4f8e5ec-c1b5-54d0-9327-994a8bd28f4f'
(
    vintage UInt16 COMMENT 'The TIGER/Line year. 2012-2019 are 2010-census ZCTAs, 2020-2025 are 2020-census',
    zcta String COMMENT 'The five-character code, leading zeros kept - 01001 is Agawam, Massachusetts',
    land_m2 UInt64 COMMENT 'Land area in square metres, as the Bureau computed it',
    water_m2 UInt64,
    lat Float64 COMMENT 'An internal point, guaranteed to fall inside the area - not the centroid, which for a C-shaped ZCTA need not',
    lon Float64,
    geom MultiPolygon COMMENT 'The boundary. Several polygons where a ZCTA is split by water or an enclave, and inner rings where it has holes'
)
ENGINE = MergeTree
ORDER BY (vintage, zcta)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
