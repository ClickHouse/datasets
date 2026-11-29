-- MSHA Contractor Employment/Production (quarterly): what independent contractors working at mines
-- reported each quarter since 2000 - employees, hours and coal production by contractor and subunit.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/ContractorProdQuarterly.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_contractor_prod_quarterly UUID 'd96ee6d4-5bbd-5f99-b220-6486fa29620b'
(
    contractor_id    String COMMENT 'Identification number assigned by MSHA for a legal entity acting as a contractor at a mine.',
    contractor_name  String COMMENT 'The name of the contractor that reported this information.',
    cal_yr           Nullable(Int32) COMMENT 'The 4-digit calendar year of the employment/production data.',
    cal_qtr          Nullable(Int32) COMMENT 'The single-digit calendar quarter for which the employment and production data is reported.',
    fiscal_yr        Nullable(Int32) COMMENT 'The 4-digit fiscal year of the employment/production data.',
    fiscal_qtr       Nullable(Int32) COMMENT 'The single-digit fiscal quarter for which the employment and production data is reported.',
    subunit_cd       LowCardinality(String) COMMENT 'Code that identifies the location/operation within a mine.',
    subunit          LowCardinality(String) COMMENT 'Narrative description of each subunit code: (01) Underground; (02) Surface at underground; (03) Strip, quarry, open pit; (04) Auger; (05) Culm bank/refuse pile; (06) Dredge; (12) Other mining; (17) Independent shops or yards; (30) Mill operation/preparation plant; (99) Office workers at mine site.',
    avg_employee_cnt Nullable(Int64) COMMENT 'Average number of employees reported by the contractor for the applicable quarter, subunit and year beginning with 2000. May be zero.',
    hours_worked     Nullable(Int64) COMMENT 'Total employee hours reported by the contractor during the quarter for this subunit, year and quarter. May be zero.',
    coal_production  Nullable(Int64) COMMENT 'Quarterly coal production, in tons, reported by the contractor for the applicable subunit. Can be zero or null values.',
    coal_metal_ind   LowCardinality(String) COMMENT 'Identifies if the employment and production are being reported for a Coal or Metal/Non-Metal mine.'
)
ENGINE = MergeTree
ORDER BY (contractor_id, subunit_cd)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
