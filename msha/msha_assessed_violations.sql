-- MSHA Assessed Violations: every violation since 2000 that was assessed a civil penalty, about 3
-- million, with the full penalty calculation of 30 CFR Part 100 - the points for gravity,
-- negligence, history (violations per inspection day, repeat violations), mine and controller size
-- and good faith - the proposed and current assessment, the interest, and what was paid.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/AssessedViolations.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_assessed_violations UUID '89da4a4e-a967-54e1-9d86-f987da66ed97'
(
    event_nbr                     String COMMENT 'A preassigned number used to identify each inspection, investigation, audit, survey, etc. Use to join to the Inspections and Violations tables.',
    violation_no                  String COMMENT 'Citation/order number assigned to each citation written during an inspection. This is a unique key to the file that can be used to join to the Violations table.',
    mine_id                       String COMMENT 'Mine ID at which the violation is issued.',
    violator_id                   String COMMENT 'Violator ID, which is the Operator ID, Contractor ID, Miner ID or Agent ID depending on the Violator type.',
    violator_name                 String COMMENT 'The name of the Operator or Contractor at the time of the Assessment.',
    violator_type_cd              LowCardinality(String) COMMENT 'Specifies the type of Violator, either Operator, Contractor, Agent or Miner (listed in common table Violator Type Codes).',
    coal_metal_ind                LowCardinality(String) COMMENT 'Identifies if the violation was issued at a Coal(C) or Metal/Non-Metal (M) mine.',
    office_cd                     LowCardinality(String) COMMENT 'MSHA assigned code identifying an office within a program area. MSHA organization to which the mine is assigned.',
    assess_case_no                String COMMENT 'Assessment Control Number.',
    primary_action_cd             LowCardinality(String) COMMENT 'Primary Section of Act which gives the MSHA Inspector the authority to take the action specified by this Issuance. More than one type of action may be cited.',
    sig_sub_ind                   LowCardinality(String) COMMENT 'An indicator as to whether or not the gravity is determined by the inspector to be significant and substantial.',
    mine_act_section_cd           LowCardinality(String) COMMENT 'Unique Section of the Mine Act. The format is exactly as it appears in the Mine Act.',
    good_faith_ind                LowCardinality(String) COMMENT 'Shows if Good Faith Reduction is applied to the Assessment.',
    excessive_history_ind         LowCardinality(String) COMMENT 'An indicator used for non S&S Violations showing if the Violator has an excessive history of Violations.',
    cfr_standard_cd               String COMMENT 'The 30 CFR Standard that the operator files to modify.',
    citation_type_cd              LowCardinality(String) COMMENT 'Specifies the type of Citation: Citation, Order, Notice or Safeguard.',
    assess_type_cd                LowCardinality(String) COMMENT 'Unique code abbreviation for Special Assessment Codes: DiscriminationDocket, Regular, Single or Special.',
    assess_case_status_cd         LowCardinality(String) COMMENT 'The Status Code for this Assessment Case Status: Closed, Invalid, Printed or Received',
    assess_case_status_dt         Nullable(Date32) COMMENT 'Date the Assessment Case Status was assigned.',
    occurrence_dt                 Nullable(Date32) COMMENT 'Actual date of occurrence of the violation. This is an important new date. It allows the citation to be matched with the exact Operator by date.',
    issue_dt                      Nullable(Date32) COMMENT 'Date the citation was issued.',
    final_order_dt                Nullable(Date32) COMMENT 'Date that this Assessment becomes a Final Order. This date is set when the CRR date (Certified Return Receipt date) is set. Note that this can be a projected future date that is set as soon as the CRR is entered.',
    bill_print_dt                 Nullable(Date32) COMMENT 'Date the bill was printed. This date always represents the first time the bill was printed.',
    bill_print_fiscal_yr          Nullable(Int32) COMMENT 'The fiscal year associated with the Bill Print Date.',
    proposed_penalty_amt          Nullable(Float64) COMMENT 'The original dollar value of the proposed penalty prior to any modifications such as those possibly resulting from a decision on a contested case. Stored in database as character with decimal.',
    current_assessment_amt        Nullable(Float64) COMMENT 'This is the dollar amount due for this Collectable. Stored in database as character with decimal.',
    mineact_interest_amt          Nullable(Float64) COMMENT 'This is the dollar amount due for this Collectable. Stored in database as character with decimal.',
    exlate_interest_amt           Nullable(Float64) COMMENT 'Excessive late payment interest amount. Stored in database as character with decimal.',
    paid_proposed_penalty_amt     Nullable(Float64) COMMENT 'Dollar amount applied to this Collectable Amount. Stored in database as character with decimal.',
    paid_mineact_interest_amt     Nullable(Float64) COMMENT 'Dollar amount applied to this Collectable Amount. Stored in database as character with decimal.',
    paid_exlate_interest_amt      Nullable(Float64) COMMENT 'Dollar amount applied to this Collectable Amount. Stored in database as character with decimal.',
    penalty_points                Nullable(Int64) COMMENT 'The penalty points for Operator or Contractor violation history, which are based on the number of assessed violations in a preceding 24-month period.',
    gravity_persons_points        Nullable(Int64) COMMENT 'Points calculated for the value assigned for number of persons affected gravity.',
    gravity_injury_points         Nullable(Int64) COMMENT 'Points calculated for the value assigned for severity of injury gravity.',
    gravity_likelihood_points     Nullable(Int64) COMMENT 'Points calculated for the value assigned for Likelihood of Occurrence gravity.',
    negligence_points             Nullable(Int64) COMMENT 'Points calculated for the value assigned for Negligence.',
    contractor_size_points        Nullable(Int64) COMMENT 'Points calculated for the size of the Contractor at the time of the violation if the violator is a Contractor.',
    good_faith_points             Nullable(Int64) COMMENT 'Points calculated for good faith.',
    violator_violation_cnt        Nullable(Int64) COMMENT 'Total number of assessed violations for this violator at this mine during the violation history period. Used in penalty calculation. Applies to an Operator or a Contractor.',
    violator_inspection_day_cnt   Nullable(Int64) COMMENT 'Number of inspections for this Operator at this mine during the violation history period. Used in penalty calculation. Does not apply to Contractor.',
    vpid                          Nullable(Float64) COMMENT 'Violations per inspection day. The calculation for this value is Violator Violation Count / Violator Inspection Day Count. Stored in database as character with decimal.',
    violation_per_insp_day_points Nullable(Int64) COMMENT 'Points calculated for the Violations per inspection day (VPID). This column is also used for the Contractor Violations per Year points (CVPY), when the violator is a Contractor.',
    violator_repeated_viol_cnt    Nullable(Int64) COMMENT 'The number of repeat violations calculated for this assessment',
    rpid                          Nullable(Float64) COMMENT 'Repeated violations per inspection day. The calculation for this value is Violator Repeated Violation Count / Violator Inspection Day Count. Stored in database as character with decimal.',
    violator_repeated_viol_points Nullable(Int64) COMMENT 'Points calculated for the Repeated Violation Count',
    violator_mine_hrs             Nullable(Int64) COMMENT 'Operator''s hours worked at the mine, used in Penalty calculation. This value is stored in order to have a record of the calculation made at the time of the Assessment. This value does not change later even if the Operator data changes.',
    violator_production_amt       Nullable(Int64) COMMENT 'Operator''s tonnage used in Penalty calculation. This value is stored in order to have a record of the calculation made at the time of the Assessment. This value does not change later even if the Operator data changes.',
    size_of_mine                  Nullable(Int64) COMMENT 'For Metal mines, this is the Violator Hours. For Coal mines, this is the Violator Production Amount.',
    mine_size_points              Nullable(Int64) COMMENT 'For Metal mines, this is the Violator Hours. For Coal mines, this is the Violator Production Amount.',
    controller_hrs                Nullable(Int64) COMMENT 'Controller''s hours worked at the mine, used in Penalty calculation. This value is stored in order to have a record of the calculation made at the time of the Assessment. This value does not change later even if the Operator or Controller data changes.',
    controller_production_amt     Nullable(Int64) COMMENT 'Controller''s tonnage used in Penalty calculation. This value is stored in order to have a record of the calculation made at the time of the Assessment. This value does not change later even if the Operator or Controller data changes.',
    size_of_controlling_entity    Nullable(Int64) COMMENT 'For Metal mines, this is the Controller Hours. For Coal mines, this is the Controller Production Amount.',
    controller_size_points        Nullable(Int64) COMMENT 'Points calculated for the size of the Controller of the Operator at the time of the violation.',
    delinquent_dt                 Nullable(Date32) COMMENT 'Date this Assessment becomes delinquent for payment of penalty and other collectable amounts. This date is set when the CRR Date is set for the Assessment Case (may be a future date). Do not use this date alone to determine if this Assessment is delinquent. This date is always populated, whether or not the Assessment is delinquent.',
    history_start_dt              Nullable(Date32) COMMENT 'Calculated start date of the history period for the Violator for the calculation of penalty points for this Assessment.',
    history_end_dt                Nullable(Date32) COMMENT 'Calculated end date of the history period for the Violator for the calculation of penalty points for this Assessment.',
    violator_start_dt             Nullable(Date32) COMMENT 'Start Date of the Operator at the Mine, for the period in which the violation occurred. This value does not change later even if the Operator stops operating the Mine, because it needs to stay as the start date of the Operator at the time of the Assessment.',
    violator_end_dt               Nullable(Date32) COMMENT 'End Date of the Operator at the Mine, for the period in which the violation occurred. This value does not change later even if the Operator stops operating the Mine, because it needs to stay as the end date of the Operator at the time of the Assessment.'
)
ENGINE = MergeTree
ORDER BY (mine_id, violation_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
