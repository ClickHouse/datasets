-- MSHA Employment/Production (yearly): the annual sums of msha_mines_prod_quarterly, by mine, year
-- and subunit, for mine-years with a non-zero average quarterly employment. MSHA's column names in
-- this file differ from its definition file (CURR_MINE_NM, ANNUAL_HRS, C_M_IND ...); the file's are
-- used here and the definition's descriptions are attached to them by meaning.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/MinesProdYearly.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_mines_prod_yearly UUID 'c6a36a02-aa1e-5575-b632-f2237f1930d6'
(
    mine_id            String COMMENT 'Identification number assigned to the operation by MSHA. Use mine_id to join to the Mines table.',
    curr_mine_nm       String COMMENT 'Current mine name.',
    state_abbr         LowCardinality(String) COMMENT 'State in which the mine is located that is reporting employment and coal production.',
    subunit_cd         LowCardinality(String) COMMENT 'Code that identifies the location within a mine.',
    subunit_desc       LowCardinality(String) COMMENT 'Description of the subunit code referring to a location within a mine: (01) Underground operation; (02) Surface operation at underground mine; (03) Strip, quarry or open pit; (04) Auger (Coal only); (05) Culm bank or refuse pile (Coal only); (06) Dredge; (12) Other surface(Metal/Non-Metal only); (17) Independent shop or yard; (30) Mill operation, preparation plant or breaker; (99) Office workers at mine site.',
    calendar_yr        Nullable(Int32) COMMENT 'The 4-digit year on which the record is summarized.',
    annual_hrs         Nullable(Int64) COMMENT 'The annual summation of hours where the average quarterly employment is greater than zero with grouping by calendar year, subunit code and mine id.',
    annual_coal_prod   Nullable(Int64) COMMENT 'The annual summation of coal production where the average quarterly employment is greater than zero with grouping by calendar year, subunit code and mine id. Production may not have been reported and may not contain data (null values).',
    avg_annual_empl    Nullable(Int64) COMMENT 'The average of the quarterly average employee count, where the average quarterly employment is greater than zero and is grouped by calendar year, subunit code and mine ID.',
    avg_employee_hours Nullable(Int64) COMMENT 'Average employee hours derived by the following: hours reported for year / avg subunit employment for year',
    c_m_ind            LowCardinality(String) COMMENT 'Identifies if the employment and production are being reported for a Coal or Metal/Non-Metal mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id, subunit_cd)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
