-- MSHA Controller/Operator History: who has operated each mine and which legal entity controlled
-- that operator, with start and end dates - the ownership history of every mine. One row per
-- (mine, operator period, controller period). An end date that is NULL is the current one.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/ControllerOperatorHistory.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_controller_operator_history UUID 'd2935cd4-826b-5b43-b9c3-cb33b8878c32'
(
    controller_id       String COMMENT 'Identification number assigned by MSHA Assessments Center for a Legal Entity acting as a controller of an operator. May contain null values if this record has a mine status of New Mine and ID will be added at a later date.',
    controller_name     String COMMENT 'Either the business name or a person''s name for the Legal Entity. May contain null values if this record has a mine status of New Mine and name will be added at a later date.',
    controller_start_dt Nullable(Date32) COMMENT 'Date the controller started as the controller of the operator at the mine.',
    controller_end_dt   Nullable(Date32) COMMENT 'Date the controller ceased to control the operator.',
    controller_type     LowCardinality(String) COMMENT 'Designates whether the controller is a Company name or a Person.',
    coal_metal_ind      LowCardinality(String) COMMENT 'Identifies if the mine is a Coal or Metal/Non-Metal mine.',
    mine_id             String COMMENT 'Identification number assigned to the mine by MSHA. It is a unique primary key to join to the Inspections, Mine Address, Accidents, Annual Employ/Prod and Qrtly Employ/Prod tables.',
    mine_name           String COMMENT 'Name of the mine as designated on the Legal ID Form (LID) or Mine Information Form (MIF).',
    mine_status         LowCardinality(String) COMMENT 'Status of the mine at this point in time. Values are Abandoned, Abandoned and Sealed, Active, Intermittent, New Mine, NonProducing and Temporarily Idled.',
    operator_id         String COMMENT 'Identification number assigned by MSHA Assessments Center for a Legal Entity acting as an operator at a mine. May contain null values if this record has a status of New Mine. If it is a New Mine, this information will be entered into the system at a future date.',
    operator_name       String COMMENT 'The operator name as updated by a LID (Legal ID Form) or MIF (Mine Information Form) at this point in time. If the last action is a LID, it will be updated if Assessments updates the name when it is approved. A new MIF will subsequently overwrite the mine''s operator name. May contain null values if this record has a status of New Mine. If it is a New Mine, this information will be entered into the system at a future date.',
    operator_start_dt   Nullable(Date32) COMMENT 'Start date of the operating period at the mine.',
    operator_end_dt     Nullable(Date32) COMMENT 'End date of the operating period at the mine. If no date appears, the operator is still active.'
)
ENGINE = MergeTree
ORDER BY (mine_id, operator_id, controller_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
