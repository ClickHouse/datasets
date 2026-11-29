-- MSHA Civil Penalty Dockets and Decisions: civil penalty dockets in litigation and those settled or
-- decided by an administrative law judge or the Commission, one row per violation on a docket, with
-- the original proposed penalty and the decided amount. Discrimination dockets and agent/miner
-- dockets are excluded by MSHA. The judges named are officials of the Review Commission acting in
-- that capacity.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/CivilPenaltyDocketsDecisions.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_civil_penalty_dockets UUID '9be84857-ddd2-5c18-a13d-ecde8ba9c974'
(
    assess_case_no          String COMMENT 'Assessment Control Number.',
    docket_no               String COMMENT 'The Docket Number assigned by the Court to this group of Assessments being contested.',
    violator_id             String COMMENT 'Depending on the violator type, this is either an Operator ID, a Contractor ID, a Miner ID or an Agent ID.',
    violator_name           String COMMENT 'Name of the Violator at the time of the most recent Violation at the associated Mine.',
    violation_no            String COMMENT 'Preassigned citation/order/safeguard number of the initial action.',
    violation_type_code     LowCardinality(String) COMMENT 'Specifies the type of Violation: Citation, Order.',
    mine_id                 String COMMENT 'Identification number assigned to the Mine by MSHA.',
    contest_dt              Nullable(Date32) COMMENT 'The date the Hearing Request was received at the Assessments office.',
    recipient               LowCardinality(String) COMMENT 'Indicator of whether a Solicitor or CLR is designated to receive this Contest Case.',
    petition_filed_dt       Nullable(Date32) COMMENT 'Date the CLR/Solicitor filed the petition with the Commission.',
    decision_type_code      LowCardinality(String) COMMENT 'Code specifying the type of Decision.',
    decision_type_code_desc LowCardinality(String) COMMENT 'Description of each Docket Decision Type.',
    decision_by_code        LowCardinality(String) COMMENT 'Code specifying what entity made this DecisionDescription of each Decision By Code.',
    decision_by_code_desc   LowCardinality(String) COMMENT 'Description of each Decision By Code.',
    decision_by_other_desc  LowCardinality(String) COMMENT 'Description of who who made the decision when a Decision By Code of Other is entered.',
    decision_dt             Nullable(Date32) COMMENT 'Date this Decision was made for the contested Assessment.',
    assess_type_code        LowCardinality(String) COMMENT 'Description of the type of assessment.',
    original_penalty_amt    Nullable(Float64) COMMENT 'The original proposed penalty amount after good faith reduction has been applied, if applicable (format 99999999.99).',
    decision_penalty_amt    Nullable(Float64) COMMENT 'The penalty amount specified in the Decision for the contested assessment (format 99999999.99).',
    non_delinquent_period   Nullable(Int64) COMMENT 'Number of days guaranteed by the judge for payment.',
    judge_first_name        LowCardinality(String) COMMENT 'First Name of Judge who made the decision.',
    judge_middle_initial    LowCardinality(String) COMMENT 'Middle initial of Judge who made the decision.',
    judge_last_name         LowCardinality(String) COMMENT 'Last Name of Judge who made the decision.',
    appeal_to_code          LowCardinality(String) COMMENT 'Code specifying what entity the Decision was appealed to.',
    appeal_to_code_desc     LowCardinality(String) COMMENT 'Description of each Appeal to Code.',
    appeal_to_other_desc    String COMMENT 'Description of whom the decision was appealed to when an Appeal To Code of Other is entered.',
    appeal_by_code          LowCardinality(String) COMMENT 'Code specifying what entity the Decision was appealed by.Description of each Appeal By Code.',
    appeal_by_code_desc     LowCardinality(String) COMMENT 'Description of each Appeal By Code.',
    appeal_dt               Nullable(Date32) COMMENT 'Date the Decision was appealed, if applicable.'
)
ENGINE = MergeTree
ORDER BY (mine_id, docket_no, violation_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
