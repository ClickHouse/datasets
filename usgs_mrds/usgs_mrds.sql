-- MRDS, the USGS Mineral Resources Data System: 304,632 mines, prospects and mineral occurrences
-- worldwide, one row each, as the USGS's own one-row-per-site digest (mrds.csv) gives them.
--
-- Built over several decades from the US Bureau of Mines' MILS/MAS and the USGS's own records,
-- by hundreds of reporters. Coverage is meant to be complete for the United States and is
-- patchy elsewhere. **Systematic updates stopped in 2011** - the USGS is replacing it with
-- USMIN for the conterminous US and ARDF for Alaska - so treat every operating status, owner and
-- production figure as of the date of the report it came from, not as current. The geology does
-- not go out of date.
--
-- This table is the digest. The full relational database behind it - 35 tables of names,
-- commodities, ore minerals, ownership, production, reserves, references - is in
-- `usgs_mrdata_records` under `source = 'mrds'`, joined on `dep_id`. That dump is dated
-- 2019-03, this one 2022-08, so a few hundred sites differ between them.
--
-- Public domain (a work of the United States government).
ATTACH TABLE datasets.usgs_mrds UUID 'edfbc086-5ab8-5471-a99e-9986e4790c7f'
(
    dep_id UInt32 COMMENT 'MRDS record id, eight digits. The key of everything in usgs_mrdata_records under source = ''mrds''',
    url String COMMENT 'The full report for the site on mrdata.usgs.gov',
    mrds_id LowCardinality(String) COMMENT 'The older USGS MRDS record number (e.g. D002208, M050123)',
    mas_id String COMMENT 'The US Bureau of Mines MAS/MILS sequence number, where the record came from there',
    site_name String COMMENT 'Current name of the site',
    latitude Nullable(Float64) COMMENT 'WGS 84 degrees. NULL for the 19 records without a position',
    longitude Nullable(Float64) COMMENT 'WGS 84 degrees, west negative',
    region LowCardinality(String) COMMENT 'Continent code: NA, SA, EU, AS, AF, OC, AN, CR (Caribbean); a few are two, e.g. ''EU, AS''',
    country LowCardinality(String),
    state LowCardinality(String) COMMENT 'State or province',
    county LowCardinality(String),
    com_type LowCardinality(String) COMMENT 'Commodity type: M metallic, N non-metallic, E energy, B both metallic and non-metallic',
    commod1 Array(LowCardinality(String)) COMMENT 'Primary commodities, split from the source''s comma-separated list: [''Gold'', ''Silver'']',
    commod2 Array(LowCardinality(String)) COMMENT 'Secondary commodities',
    commod3 Array(LowCardinality(String)) COMMENT 'Tertiary commodities',
    oper_type LowCardinality(String) COMMENT 'Operation type: Surface, Underground, Surface-Underground, Placer, Unknown, ...',
    dep_type String COMMENT 'Deposit type as the reporter described it',
    prod_size LowCardinality(String) COMMENT 'Production size: S small, M medium, L large, N none, Y yes but unknown size, U unknown',
    dev_stat LowCardinality(String) COMMENT 'Development status: Producer, Past Producer, Prospect, Occurrence, Plant, Unknown',
    ore String COMMENT 'Ore minerals, comma-separated',
    gangue String COMMENT 'Gangue minerals, comma-separated',
    other_matl String COMMENT 'Other materials present',
    orebody_fm String COMMENT 'Form of the ore body',
    work_type LowCardinality(String) COMMENT 'Type of workings',
    model String COMMENT 'Deposit model (Cox and Singer and others)',
    alteration String,
    conc_proc String COMMENT 'Concentration processes',
    names String COMMENT 'Other names the site has been known by',
    ore_ctrl String COMMENT 'Ore controls',
    reporter String COMMENT 'Who reported the record',
    hrock_unit String COMMENT 'Host rock: geologic unit',
    hrock_type String COMMENT 'Host rock: rock type',
    arock_unit String COMMENT 'Associated rock: geologic unit',
    arock_type String COMMENT 'Associated rock: rock type',
    structure String,
    tectonic String COMMENT 'Tectonic setting',
    ref String COMMENT 'References, as the digest abbreviates them',
    yfp_ba LowCardinality(String) COMMENT 'Qualifier on yr_fst_prd: Before, After or empty',
    yr_fst_prd Nullable(Int16) COMMENT 'First year of production',
    ylp_ba LowCardinality(String) COMMENT 'Qualifier on yr_lst_prd',
    yr_lst_prd Nullable(Int16) COMMENT 'Last year of production',
    dy_ba LowCardinality(String) COMMENT 'Qualifier on disc_yr',
    disc_yr Nullable(Int16) COMMENT 'Year of discovery',
    prod_yrs String COMMENT 'Years of production, free text',
    discr String COMMENT 'Discoverer',
    score LowCardinality(String) COMMENT 'Completeness grade the USGS gave the record, A (most complete) to E',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((ifNull(longitude, 0) + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(ifNull(latitude, 0), -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), dep_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
