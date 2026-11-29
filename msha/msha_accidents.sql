-- MSHA Accident Injuries: every accident, injury and illness reported by mine operators and
-- contractors since 2000 on MSHA Form 7000-1, about 276,000: when and where it happened, what kind
-- of accident, the equipment, the occupation and activity of the injured miner, the nature of the
-- injury and the body part, days lost and restricted, and the operator's narrative. The injured
-- person is not named; MSHA does not publish names in this file.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/Accidents.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_accidents UUID 'da86002e-b37a-5012-882a-f5e652b4c7fa'
(
    mine_id             String COMMENT 'Identification number assigned to the mine by MSHA. It is the mine identification number of the mine where the accident/injury/illness occurred. Use mine_id to join to the Mines and Inspections tables. Use mine_id and cal_yr to join to mine_id and cal_yr in Qrtly and Annual Employ Emprod tables.',
    controller_id       String COMMENT 'Identification number assigned by MSHA Assessments for a Legal Entity acting as a controller of an operator at the time of the accident. May contain null values.',
    controller_name     String COMMENT 'Name of the controller active at the time of the accident. May contain null values.',
    operator_id         String COMMENT 'Identification number assigned by MSHA for a Legal Entity acting as an operator at a mine at the time of the accident. May contain null values.',
    operator_name       String COMMENT 'Name of the operator active at the time of the accident. May contain null values.',
    contractor_id       String COMMENT 'Identification number assigned by MSHA for companies working as contractors at a mine. It is the contractor id of the contractor or contractor employee involved in the accident/injury. May contain null values if the accident did not involve a contractor.',
    document_no         String COMMENT 'Document number assigned to the accident/injury form. The first number designates the type of document: (1) employment, (2) injury and (3) closing document. The next seven are the Julian date (YYYYDDD). The last four characters are a sequential number.',
    subunit_cd          LowCardinality(String) COMMENT 'Code that identifies the location within a mine where the accident/injury/illness occurred.',
    subunit             LowCardinality(String) COMMENT 'Description of the subunit code referring to the location within a mine where the accident/injury/illness occurred: (01) Underground; (02) Surface at underground; (03) Strip, quarry, open pit; (04) Auger; (05) Culm bank/refuse pile; (06) Dredge; (12) Other mining; (17) Independent shops or yards; (30) Mill operation/preparation plant; (99) Office workers at mine site.',
    accident_dt         Nullable(Date32) COMMENT 'Date the accident/injury/illness occurred (mm/dd/yyyy).',
    cal_yr              Nullable(Int32) COMMENT 'Calendar Year in which the accident/injury/illness occurred. It is based on the accident date.',
    cal_qtr             Nullable(Int32) COMMENT 'Calendar Quarter in which the accident/injury/illness occurred. It is based on the accident date.',
    fiscal_yr           Nullable(Int32) COMMENT 'Fiscal Year in which the accident/injury/illness occurred. MSHA''s fiscal year begins October 1 and ends September 30. It is based on the accident date.',
    fiscal_qtr          Nullable(Int32) COMMENT 'Fiscal Quarter in which the accident/injury/illness occurred. It is based on the accident date.',
    accident_time       String COMMENT 'Time the accident/injury/illness occurred (24-hour clock).',
    degree_injury_cd    LowCardinality(String) COMMENT 'Code identifying the degree of injury/illness to the individual.',
    degree_injury       LowCardinality(String) COMMENT 'Description of the degree of injury/illness to the individual: (00) Accident only; (01) Fatality; (02) Permanent total or permanent partial disability; (03) Days away from work only; (04) Days away from work and restricted activity; (05) Days restricted activity only; (06) No days away from work, no restrictions; (07) Occupational illness not degree 1-6; (08) Injuries due to natural causes; (09) Injuries involving non-employees; (10) All other cases (incl. 1st aid); (?) No value found.',
    fips_state_cd       LowCardinality(String) COMMENT 'Federal Information Processing Standard (FIPS) state code. It refers to the state in which accident/injury/illness occurred.',
    ug_location_cd      LowCardinality(String) COMMENT 'Code identifying the underground location where the accident/injury/illness occurred.',
    ug_location         LowCardinality(String) COMMENT 'Description of the underground location code where the accident/injury/illness occurred: (01) Vertical shaft; (02) Slope/inclined shaft; (03) Face; (04) Intersection; (05) Underground shop/office; (06) Last open crosscut; (07) Inby permanent support; (08) Haulageway; (09) Other entry (not haulageway); (98) Other; (99) Not Marked; (?) No value found.',
    ug_mining_method_cd LowCardinality(String) COMMENT 'Description of the underground mining method code where the accident/injury/illness occurred.',
    ug_mining_method    LowCardinality(String) COMMENT 'Description of the underground mining method code where the accident/injury/illness occurred: (01) Longwall; (02) Shortwall; (03) Conventional Stoping; (05) Continuous Miner; (06) Hand; (07) Caving; (08) Other; (?) No Value Found.',
    mining_equip_cd     LowCardinality(String) COMMENT 'Code to designate the type of equipment involved in the incident. May be ''?'' if invalid code.',
    mining_equip        LowCardinality(String) COMMENT 'Description for the type of mining equipment involved in the accident. May be ''No Value Found'' if invalid mining equipment code.',
    equip_mfr_cd        LowCardinality(String) COMMENT 'Codes that identify the manufacturer of equipment involved in the incident. May be ''?'' if invalid code.',
    equip_mfr_name      LowCardinality(String) COMMENT 'Mining machine manufacturer of a machine involved in an accident. May be ''No Value Found'' if invalid equipment manufacture code.',
    equip_model_no      String COMMENT 'Model number that identifies the equipment involved in the incident.',
    shift_begin_time    LowCardinality(String) COMMENT 'Time the shift started (24-hour clock) during which the incident occurred.',
    classification_cd   LowCardinality(String) COMMENT 'Accident or injury classification code. The accident classification identifies the circumstances which contributed most directly to the resulting accident.',
    classification      LowCardinality(String) COMMENT 'Description of the accident classification code that identifies the circumstances which contributed most directly to the resulting accident.',
    accident_type_cd    LowCardinality(String) COMMENT 'The accident type code identifies the event which directly resulted in the reported injury/accident.',
    accident_type       LowCardinality(String) COMMENT 'Description of the accident type code.',
    no_injuries         Nullable(Int64) COMMENT 'Number of reportable injuries or illnesses resulting from the accident. Zero is a valid number if no employees were injured in the accident or if the injury was not reportable.',
    tot_exper           Nullable(Float64) COMMENT 'Total mining experience of the person affected calculated in decimal years. The calculation uses both the years and months experience. May contain null values.',
    mine_exper          Nullable(Float64) COMMENT 'Total experience at a specific mine of the person affected calculated in decimal years. The calculation uses both the years and months experience at the mine. May contain null values.',
    job_exper           Nullable(Float64) COMMENT 'Experience in the job title of the person affected calculated in decimal year. The calculation uses both the years and months experience. May contain null values.',
    occupation_cd       LowCardinality(String) COMMENT 'Three-digit occupation code of the accident victim''s regular job title.',
    occupation          LowCardinality(String) COMMENT 'Description of the occupation code.',
    activity_cd         LowCardinality(String) COMMENT 'Code for the specific activity the accident victim was performing at the time of the incident. May be ''?'' if invalid code.',
    activity            LowCardinality(String) COMMENT 'Description of the activity code. May be ''No Value Found'' if activity code is invalid.',
    injury_source_cd    LowCardinality(String) COMMENT 'Code identifying the source of the injury or illness. The source of injury identifies the object, substances, exposure or bodily motion which directly produced or inflicted the injury. May be ''?'' if invalid code.',
    injury_source       LowCardinality(String) COMMENT 'Description of the injury source code. May have a description of ''No Value Found'' if invalid injury source code.',
    nature_injury_cd    LowCardinality(String) COMMENT 'The nature of injury identifies the injury in terms of its principle physical characteristics. May be ''?'' if invalid code.',
    nature_injury       LowCardinality(String) COMMENT 'Description of the nature of the victim''s injury. May have a description of ''No Value Found'' if invalid nature of injury code.',
    inj_body_part_cd    LowCardinality(String) COMMENT 'Code identifying the part of the body affected by an injury. May be ''?'' if invalid code.',
    inj_body_part       LowCardinality(String) COMMENT 'Description of the part of the body affected by an injury. May have a description of ''No Value Found'' if invalid injured body part code.',
    schedule_charge     Nullable(Int64) COMMENT 'Charge in days lost for any permanent injury/illness. Example: 6000 days for a death, 2400 days for the loss of a foot at the ankle. May contain data (null values) if situation does not apply.',
    days_restrict       Nullable(Int64) COMMENT 'Number of days of restricted work activity due to the injury/illness. May contain null values if situation does not apply.',
    days_lost           Nullable(Int64) COMMENT 'Actual days lost from work due to the injury/illness. May not contain null values if situation does not apply.',
    trans_term          LowCardinality(String) COMMENT 'Indicates if the injured/ill employee was permanently transferred or terminated (Y or N). May contain null values if situation does not apply.',
    return_to_work_dt   Nullable(Date32) COMMENT 'Date the injured/ill employee returned to work (mm/dd/yyyy). May contain null values if situation does not apply.',
    immed_notify_cd     LowCardinality(String) COMMENT 'Code describing if the accident is one of the 12 types immediately reportable to MSHA.',
    immed_notify        LowCardinality(String) COMMENT 'Description of the Immediate Notification code: (01) Death; (02) Serious injury; (03) Entrapment; (04) Inundation; (05) Gas of dust ignition; (06) Mine fire; (07) Explosives; (08) Roof fall; (09) Outburst; (10) Impounding dam; (11) Hoisting; (12) Offsite; (13) Not marked; (?) No value found.',
    invest_begin_dt     Nullable(Date32) COMMENT 'Date the MSHA accident investigation started (mm/dd/yyyy).',
    narrative           String COMMENT 'Narrative description of the accident/injury/illness.',
    closed_doc_no       String COMMENT 'Document number assigned to the Returned to Duty form. The first character is designated as a ''3'' for the closing document. The next seven are the Julian date (YYYYDDD). The last four characters are a sequential number. May contain null values.',
    coal_metal_ind      LowCardinality(String) COMMENT 'Identifies if the accident occurred at a Coal or Metal/Non-Metal mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id, document_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
