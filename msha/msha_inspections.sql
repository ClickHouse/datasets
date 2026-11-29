-- MSHA Inspections: every mine inspection MSHA has conducted since 2000 - about 1.2 million - with
-- the inspection type (activity code), begin and end dates, the operator and controller at the time,
-- what was examined (sections, shafts, impoundments, ...), how many samples were taken, and the
-- inspector hours. event_no is the inspection's key and links to msha_violations. Compliance
-- assistance visits are not included.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/Inspections.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_inspections UUID 'b3debc95-0832-5c64-bc60-c09ca853d853'
(
    event_no                       String COMMENT 'A unique number used to identify each inspection, investigation, audit, survey, etc. (event). Primary key to join to the Violations table. One event number can be associated with one or more violations.',
    mine_id                        String COMMENT 'Identification number assigned to the operation inspected by MSHA . Use mine id to join to Mines table.',
    inspection_begin_dt            Nullable(Date32) COMMENT 'Start date of the inspection (mm/dd/yyyy).',
    inspection_end_dt              Nullable(Date32) COMMENT 'Inspection close out date (mm/dd/yyyy).',
    controller_id                  String COMMENT 'Identification number assigned by MSHA Assessments for a Legal Entity acting as a controller of an operator at the time of the inspection. May contain null values if this record pertains to a contractor working at the mine.',
    controller_name                String COMMENT 'Name of the controller active at the time of the inspection. May contain null values if this record pertains to a contractor working at the mine.',
    operator_id                    String COMMENT 'Identification number assigned by MSHA for a Legal Entity acting as an operator at a mine at the time of the inspection. May not contain data (null values) if this record pertains to a contractor working at the mine.',
    operator_name                  String COMMENT 'Name of the operator active at the time of the inspection. May contain null values if this record pertains to a contractor working at the mine.',
    cal_yr                         Nullable(Int32) COMMENT 'Calendar Year of the End Date of the inspection. May contain null values if the inspection remains open.',
    cal_qtr                        Nullable(Int32) COMMENT 'Calendar Quarter of the End Date of the inspection. May contain null values if the inspection remains open.',
    fiscal_yr                      Nullable(Int32) COMMENT 'Fiscal Year of the End Date of the inspection. MSHA''s fiscal year begins October 1 and ends September 30. May not contain data (null value) if the inspection remains open.',
    fiscal_qtr                     Nullable(Int32) COMMENT 'Fiscal quarter of the End Date of the inspection. May contain null values if the inspection remains open.',
    inspect_office_cd              LowCardinality(String) COMMENT 'Office code of the inspector involved in the inspection.',
    activity_code                  LowCardinality(String) COMMENT 'Code used to identify the type of enforcement activity.',
    activity                       LowCardinality(String) COMMENT 'Description of the inspection activity codes.',
    active_sections                Nullable(Int64) COMMENT 'Number of active working sections inspected. Can contain zeroes.',
    idle_sections                  Nullable(Int64) COMMENT 'Number of idle working sections inspected. Can contain zeroes.',
    shaft_slope_sink               Nullable(Int64) COMMENT 'Number of shaft/slope sinking construction areas inspected. Can contain zeroes.',
    impound_constr                 Nullable(Int64) COMMENT 'Number of impoundment construction operations inspected. Can contain zeroes.',
    bldg_constr_sites              Nullable(Int64) COMMENT 'Number of building construction sites inspected. Can contain zeroes.',
    draglines                      Nullable(Int64) COMMENT 'Number of draglines/shovel construction operations inspected. Can contain zeroes.',
    unclassified_constr            Nullable(Int64) COMMENT 'Number of other unclassified construction areas inspected. Can contain zeroes.',
    co_records                     LowCardinality(String) COMMENT 'Company records inspected indicator (Y or N).',
    surf_ug_mine                   LowCardinality(String) COMMENT 'Surface area/underground mine inspected indicator (Y or N).',
    surf_facility_mine             LowCardinality(String) COMMENT 'Surface mine/facililty inspected indicator (Y or N).',
    refuse_piles                   LowCardinality(String) COMMENT 'Identified refuse piles inspected indicator (Y or N).',
    explosive_storage              LowCardinality(String) COMMENT 'Explosives storage inspected indicator (Y or N).',
    outby_areas                    LowCardinality(String) COMMENT 'Outby areas inspected indicator(Y or N).',
    major_constr                   LowCardinality(String) COMMENT 'Major construction operation inspected indicator (Y or N).',
    shafts_slopes                  LowCardinality(String) COMMENT 'Shafts/slopes inspected indicator (Y or N).',
    impoundments                   LowCardinality(String) COMMENT 'Identified impoundments inspected indicator (Y or N).',
    misc_area                      LowCardinality(String) COMMENT 'Coal areas of inspection Not Elsewhere Classified (NEC) indicator (Y or N).',
    program_area                   LowCardinality(String) COMMENT 'Program area (Coal or Metal/Non-Metal) associated with the inspection.',
    sample_cnt_air                 Nullable(Float64) COMMENT 'Number of air samples collected. May contain null values if sample not taken.',
    sample_cnt_dustspot            Nullable(Float64) COMMENT 'Number of spot dust samples collected. May contain null values if sample not taken.',
    sample_cnt_dustsurvey          Nullable(Float64) COMMENT 'Number of survey samples collected. May contain null values if sample not taken.',
    sample_cnt_respdust            Nullable(Float64) COMMENT 'Number of respiratory dust samples collected. May contain null values if sample not taken.',
    sample_cnt_noise               Nullable(Float64) COMMENT 'Number of noise samples collected. May contain null values if sample not taken.',
    sample_cnt_other               Nullable(Float64) COMMENT 'Number of other samples collected. May contain null values if sample not taken.',
    nbr_inspector                  Nullable(Int64) COMMENT 'Total number of inspectors working on this inspection.',
    total_insp_hours               Nullable(Float64) COMMENT 'Total hours recorded on the Weekly Time and Activity Data form: On-Site Inspection Time (MNM), MMU Pit Time (C), Outby (Coal UG mines), Surface Area Time (C), C/O Writing On Site (MNM,C), C/O Writing Off Site, Travel, Other. Task code S,T.O hours included.',
    total_on_site_hours            Nullable(Float64) COMMENT 'Total hours recorded on the Weekly Time and Activity Data form: On-Site Inspection Time (MNM), MMU Pit Time (C), Outby (Coal UG Mines), Surface Area Time (C) and C/O Writing On Site (MNM, C). Task code S,T,O hours included.',
    coal_metal_ind                 LowCardinality(String) COMMENT 'Identifies if the inspection was at a Coal or Metal/Non-Metal mine.',
    total_insp_hrs_spvr_trainee    Nullable(Float64) COMMENT 'Total supervisory/trainee task code hours to be subtracted from TOTAL_INSP_HOURS for total on-site inspection time only.',
    total_on_site_hrs_spvr_trainee Nullable(Float64) COMMENT 'Total supervisory/trainee task code hours to be subtracted from TOTAL_ON_SITE_HOURS for total on-site inspection time only.'
)
ENGINE = MergeTree
ORDER BY (mine_id, event_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
