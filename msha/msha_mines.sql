-- MSHA Mines: every coal and metal/non-metal mine under the Mine Safety and Health Administration's
-- jurisdiction since 1970, one row per mine - about 92,000, most of them long abandoned. The current
-- status (Active, Abandoned, Abandoned and Sealed, Intermittent, NonProducing, Temporarily Idled, New
-- Mine), the current operator and controller, the commodity (SIC and canvass codes), location (state,
-- county, latitude and longitude for most) and physical attributes such as methane liberation and
-- the number of pits and tailing ponds.
--
-- mine_id is the key every other msha_ table joins on. It is a seven-character string with a leading
-- zero ('0100003'), so it stays a String.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/Mines.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_mines UUID '2a6c4944-53e6-538b-8a33-fdafbd0de17c'
(
    mine_id                     String COMMENT 'Identification number assigned to the mine by MSHA. It is a unique primary key to join to the Inspections, Mine Address, Accidents, Annual Employ/Prod and Qrtly Employ/Prod tables.',
    current_mine_name           String COMMENT 'Name of the mine as designated on the Legal ID Form (LID) or Mine Information Form (MIF).',
    coal_metal_ind              LowCardinality(String) COMMENT 'Identifies if the mine is a Coal or Metal/Non-Metal mine.',
    current_mine_type           LowCardinality(String) COMMENT 'From the Legal ID (LID) form. The types are Facility, Surface or Underground.',
    current_mine_status         LowCardinality(String) COMMENT 'Current status of the mine. Values are Abandoned, Abandoned and Sealed, Active, Intermittent, New Mine, NonProducing and Temporarily Idled.',
    current_status_dt           Nullable(Date32) COMMENT 'Date the mine obtained the current status from the Mine Information Form (MIF).',
    current_controller_id       String COMMENT 'Identification number assigned by MSHA Assessments Center for a Legal Entity acting as a controller of an operator. May contain null values if this record has a mine status of New Mine. If it is a New Mine, this information will be entered into the system at a future date.',
    current_controller_name     String COMMENT 'Either the business name or a person''s name for the Legal Entity. May contain null values if this record has a mine status of New Mine. If it is a New Mine, this information will be entered into the system at a future date.',
    current_operator_id         String COMMENT 'Identification number assigned by MSHA Assessments Center for a Legal Entity acting as an operator at a mine. May contain null values if this record has a status of New Mine. If it is a New Mine, this information will be entered into the system at a future date.',
    current_operator_name       String COMMENT 'The latest operator name as updated by a LID (legal entity id form) or MIF (mine information form). If the last action is a LID, it will be updated if Assessments updates the name when it is approved. A new MIF will subsequently overwrite the mines operator name. May contain null values if this record has a status of New Mine. If it is a New Mine, this information will be entered into the system at a future date.',
    state                       LowCardinality(String) COMMENT 'State in which the mine is located. Standard state abbreviation code.',
    bom_state_cd                LowCardinality(String) COMMENT 'Bureau of Mines (BOM) assigned state codes.',
    fips_cnty_cd                LowCardinality(String) COMMENT 'Federal Information Processing Standard county code.',
    fips_cnty_nm                String COMMENT 'Federal Information Processing Standards (FIPS) county code name.',
    cong_dist_cd                LowCardinality(String) COMMENT 'The Congressional District of the state in which the mine is located. Congressional District numbers are only unique within states, so State Code and Congressional District Code should be reported together. May contain null values.',
    company_type                LowCardinality(String) COMMENT 'Unique description for each legal entity type. Values are Corporation, Limited Liability Corporation, Other, Partnership and Sole Proprietor. May contain null values.',
    current_controller_begin_dt Nullable(Date32) COMMENT 'Start date of the operating period at the mine. May contain null values until the controller if a controller id has not yet been submitted.',
    district                    LowCardinality(String) COMMENT 'The first three characters of the Coal districts and the first two characters of the Metal districts.',
    office_cd                   LowCardinality(String) COMMENT 'MSHA code that identifies the office to which the mine is assigned. This is entered on the Mine Information Form (MIF).',
    office_name                 LowCardinality(String) COMMENT 'The name of the office to which the mine is assigned.',
    assess_ctrl_no              String COMMENT 'The most recent Assessment Control Number for a mine determined by selecting the most recent issue date of all citations associated with a mine for all associated violations regardless of the type of violator. The system creates the Assessment Control Number.',
    primary_sic_cd              LowCardinality(String) COMMENT 'This is a code derived from the SIC codes to use as a primary key for the primary commodity extracted at a mine. If it is blank, a Mine Information Form (MIF) is required from the inspector to know the true SIC code. May contain null values.',
    primary_sic                 LowCardinality(String) COMMENT 'Description of the Standard Industrial Classification Code (SIC) code for the primary commodity at a mine. May contain null values.',
    primary_sic_cd_1            LowCardinality(String) COMMENT 'Standard Industrial Classification Code that identifies the primary product of the mill or mine. May contain null values.',
    primary_sic_cd_sfx          LowCardinality(String) COMMENT 'Suffix to the Standard Industrial Classification Code (SIC) that defines the primary commodity of the mill or mine. May contain null values.',
    secondary_sic_cd            LowCardinality(String) COMMENT 'This is a code derived from the Standard Industrial Classification Code (SIC) codes to use as a primary key for the secondary commodity extracted at a mine. May contain null values.',
    secondary_sic               LowCardinality(String) COMMENT 'Description of the Standard Industrial Classification Code (SIC) code for the secondary commodity at a mine. May contain null values.',
    secondary_sic_cd_1          LowCardinality(String) COMMENT 'Standard Industrial Classification Code (SIC) that identifies the secondary product of the mill or mine. May contain null values.',
    secondary_sic_cd_sfx        LowCardinality(String) COMMENT 'Suffix to the Standard Industrial Classification Code (SIC) that defines the secondary commodity of the mill or mine. May contain null values.',
    primary_canvass_cd          LowCardinality(String) COMMENT 'Canvass code associated with the primary commodity code. This code is also known as an industry group code. Values are 1, 2, 5, 6, 7, 8.',
    primary_canvass             LowCardinality(String) COMMENT 'Unique code abbreviation for the primary industry group code for a mine. (1) Coal(Anthracite) SIC 123100; (2) Coal(Bituminous); (5) M/NM (Sand and Gravel); (6) M/NM (Stone); (7) NonMetal; (8) Metal. May contain null values.',
    secondary_canvass_cd        LowCardinality(String) COMMENT 'Canvass code associated with the secondary commodity code. This code is also known as an industry group code. Values are 1, 2, 5, 6, 7, 8.',
    secondary_canvass           LowCardinality(String) COMMENT 'Unique code abbreviation for the secondary industry group code for a mine. (1) Coal(Anthracite) SIC 123100; (2) Coal(Bituminous); (5) M/NM (Sand and Gravel); (6) M/NM (Stone); (7) NonMetal; (8) Metal. May contain null values. May contain null values.',
    current_103i                LowCardinality(String) COMMENT 'This is the description of the Mine 103I Classification Code: Hazard, Ignition or Explosion, Inspection Once Every 10-days, Inspect Once Every 15-days, Inspect Once Every 5-days, Never Had 103I Status, Removed From 103I Status. May contain null values.',
    current_103i_dt             Nullable(Date32) COMMENT 'The date the mine entered the current 103I status. May contain null values.',
    portable_operation          LowCardinality(String) COMMENT 'Indicates whether this is a portable mine or not (''Y'' or ''N'').',
    portable_fips_st_cd         LowCardinality(String) COMMENT 'The Federal Information Processing Standards (FIPS) state code if it is a portable mine. May contain null values.',
    days_per_week               Nullable(Int64) COMMENT 'Number of days per week that the mine is operational. Entered on the Mine Information Form (MIF).',
    hours_per_shift             Nullable(Int64) COMMENT 'Number of hours per shift at the mine. Entered on the Mine Information Form (MIF). May contain null values.',
    prod_shifts_per_day         Nullable(Int64) COMMENT 'Number of production shifts per 24-hour day. Entered on the Mine Information Form (MIF). May contain null values.',
    maint_shifts_per_day        Nullable(Int64) COMMENT 'Number of maintenance-only shifts per 24-hour day. Entered on the Mine Information Form (MIF). May contain null values.',
    no_employees                Nullable(Int64) COMMENT 'Number of workers employed at the mine. Entered on the Mine Information Form (MIF). May contain null values.',
    part48_training             LowCardinality(String) COMMENT 'Indicates whether MSHA is restricted from enforcing Part 48 training requirements (''Y'' or ''N'').',
    longitude                   Nullable(Float64) COMMENT 'Longitude denoting the mine location shown in the following format: XXX.XXXXXX (3.6). May contain null values.',
    latitude                    Nullable(Float64) COMMENT 'Latitude denoting the mine location shown in the following format: xx.xxxxxx (2.6). May contain null values.',
    avg_mine_height             Nullable(Int64) COMMENT 'Average mining height in inches. Coal mines only. May contain null values for Coal and Metal/Non-Metal mines.',
    mine_gas_category_cd        LowCardinality(String) COMMENT 'This categorization is used by underground Metal/Non-Metal mines and the surface mills of Subcategory I-C mines (gilsonite) mines. The purpose is to protect persons against the hazards of methane and dusts containing volatile matter. May contain null values if this does not apply.',
    methane_liberation          Nullable(Int64) COMMENT 'Methane Liberation on Section (cubic feet each 24 hrs). May contain null values if this does not apply at the mine.',
    no_producing_pits           Nullable(Int64) COMMENT 'Number of pits that are actively producing materials at the mine location (Coal only). May contain null values for both Coal and Metal/Non-Metal mines.',
    no_nonproducing_pits        Nullable(Int64) COMMENT 'Number of pits that are not producing materials at the mine location (Coal only). May contain null values if this does not apply at the mine.',
    no_tailing_ponds            Nullable(Int64) COMMENT 'Number of tailing ponds (Metal/Non-Metal mines only). May contain null values if this does not apply at the mine.',
    pillar_recovery_used        LowCardinality(String) COMMENT 'Indicator denoting whether or not a mine uses pillar recovery mining techniques (MNM only) - (''Y'' or ''N'').',
    highwall_miner_used         LowCardinality(String) COMMENT 'Indicator denoting whether or not a mine uses a highwall miner (surface coal only) (''Y'' or ''N'').',
    multiple_pits               LowCardinality(String) COMMENT 'Indicates whether there are multiple pits at the mine location (''Y'' or ''N)''.',
    miners_rep_ind              LowCardinality(String) COMMENT 'Indicates where there is a miners'' representative at the location (''Y'' or ''N'').',
    safety_committee_ind        LowCardinality(String) COMMENT 'Values are ''Y'' or ''N''.',
    miles_from_office           Nullable(Int64) COMMENT 'Driving distance to the mine/mill from the office responsible for conducting inspection. Can contain zeroes.',
    directions_to_mine          String COMMENT 'Free-form description of directions on how to get to the mine. It is input on the Legal Id Form (LID) and Mine Information Form (MIF). May contain null values.',
    nearest_town                String COMMENT 'Nearest town or city. Entered on Mine Information Form (MIF). May contain null values.'
)
ENGINE = MergeTree
ORDER BY (mine_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
