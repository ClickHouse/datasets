-- MSHA Contractor Employment/Production (yearly): the annual sums of msha_contractor_prod_quarterly,
-- by contractor, year and subunit.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/ContractorProdYearly.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_contractor_prod_yearly UUID '5e5103ea-ce4a-5934-bea9-0e678314bc97'
(
    contractor_id          String COMMENT 'Identification number assigned by MSHA for a legal entity acting as a contractor at a mine.',
    contractor_name        String COMMENT 'The name of the contractor that reported this information.',
    calendar_yr            Nullable(Int32) COMMENT 'The 4-digit year on which the record is summarized.',
    subunit_cd             LowCardinality(String) COMMENT 'Code that identifies the location/operation within a mine.',
    subunit                LowCardinality(String) COMMENT 'Narrative description of each subunit code: (01) Underground; (02) Surface at underground; (03) Strip, quarry, open pit; (04) Auger; (05) Culm bank/refuse pile; (06) Dredge; (12) Other mining; (17) Independent shops or yards; (30) Mill operation/preparation plant; (99) Office workers at mine site.',
    annual_coal_production Nullable(Int64) COMMENT 'The annual summation of coal production where the average quarterly employment is greater than zero with grouping by calendar year, subunit code and contractor ID.',
    annual_hours           Nullable(Int64) COMMENT 'The annual summation of hours where the average quarterly employment is greater than zero with grouping by calendar year, subunit code and contractor ID.',
    avg_employee_cnt       Nullable(Float64) COMMENT 'The average of the quarterly average employee count where the average quarterly employment is greater than zero and is grouped by calendar year, subunit code and contractor ID.',
    avg_employee_hours     Nullable(Int64) COMMENT 'Average employee hours derived by the following: hours reported for year (annual_hours) / avg subunit empl for year (avg_employee_cnt).',
    coal_metal_ind         LowCardinality(String) COMMENT 'Identifies if the employment and production are being reported for a Coal or Metal/Non-Metal mine.'
)
ENGINE = MergeTree
ORDER BY (contractor_id, subunit_cd)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
