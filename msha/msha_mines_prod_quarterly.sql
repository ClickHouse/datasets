-- MSHA Employment/Production (quarterly): employees, hours worked and coal production reported by
-- mine operators for each quarter since 2000, by mine and subunit (underground, surface, mill,
-- office, ...). Metal/non-metal operators are not required to report production, so coal_production
-- is meaningful for coal mines only.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/MinesProdQuarterly.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_mines_prod_quarterly UUID '872c7ac6-5e60-54d8-807e-23672dcc91a3'
(
    mine_id          String COMMENT 'Identification number assigned to the operation by MSHA. Use mine_id to join to the Mines table.',
    curr_mine_nm     String COMMENT 'Current mine name.',
    state            LowCardinality(String) COMMENT 'State in which the mine is located that is reporting employment and production.',
    subunit_cd       LowCardinality(String) COMMENT 'Code that identifies the location within a mine.',
    subunit          LowCardinality(String) COMMENT 'Description of the subunit code referring to a location within a mine: (01) Underground operation; (02) Surface operation at underground mine; (03) Strip, quarry or open pit; (04) Auger (Coal only); (05) Culm bank or refuse pile (Coal only); (06) Dredge; (12) Other surface (Metal/Non-Metal only); (17) Independent shop or yard; (30) Mill operation/preparation plant; (99) Office workers at mine site.',
    cal_yr           Nullable(Int32) COMMENT 'The 4-digit year of the employment/production data.',
    cal_qtr          Nullable(Int32) COMMENT 'The single-digit quarter for which the employment and coal production is reported.',
    fiscal_yr        Nullable(Int32) COMMENT 'The four-digit fiscal year of the employment/production data. MSHA''s fiscal year begins October 1 and ends September 30.',
    fiscal_qtr       Nullable(Int32) COMMENT 'The single-digit fiscal quarter for which the employment and production data is reported.',
    avg_employee_cnt Nullable(Float64) COMMENT 'Average number of employees reported by the operator for the applicable quarter, subunit and year beginning with 2000. Can be zero.',
    hours_worked     Nullable(Int64) COMMENT 'Total employee hours reported by the operator during the quarter for this subunit, year and quarter. Can be zero.',
    coal_production  Nullable(Int64) COMMENT 'Quarterly coal production, in tons, reported by the operator for the applicable subunit. May be zero or null values.',
    coal_metal_ind   LowCardinality(String) COMMENT 'Identifies if the employment and production are being reported for a Coal or Metal/Non-Metal mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id, subunit_cd)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
