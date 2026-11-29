-- MSHA Violations: every citation, order and safeguard issued as a result of an MSHA inspection
-- since 2000 (MSHA Form 7000-3), about 3.1 million: the section of the Act and the CFR standard
-- violated, significant-and-substantial, likelihood, injury severity, negligence, persons affected,
-- the termination and vacate dates, and the penalty proposed and paid. Vacated violations are not
-- in MSHA's file. event_no links to msha_inspections; violation_no to msha_assessed_violations.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/Violations.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_violations UUID '11554443-4519-5fee-ae9f-c3176483e273'
(
    event_no                    String COMMENT 'A preassigned number used to identify each inspection, investigation, audit, survey, etc. Use event_no to join to the Inspections table which can be joined to the Mines table with mine_id.',
    inspection_begin_dt         Nullable(Date32) COMMENT 'Start date of the inspection (mm/dd/yyyy).',
    inspection_end_dt           Nullable(Date32) COMMENT 'Inspection close out date (mm/dd/yyyy).',
    violation_no                String COMMENT 'Citation/order number assigned to each citation written during an inspection. This is a unique key to the file.',
    controller_id               String COMMENT 'Identification number assigned by MSHA Assessments for a Legal Entity acting as a controller of an operator at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    controller_name             String COMMENT 'Name of the controller active at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    violator_id                 String COMMENT 'Identification number assigned by MSHA for a Legal Entity acting as an operator at a mine at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    violator_name               String COMMENT 'Name of the operator active at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    violator_type_cd            LowCardinality(String) COMMENT 'Each Violator record represents an entity (Operator, Contractor, Agent or Miner) that has one or more violations at a mine.',
    mine_id                     String COMMENT 'Mine id of the mine where the violation was issued. Can use the mine_id to join to the Mines table.',
    mine_name                   String COMMENT 'Name of the mine where the violation was issued.',
    mine_type                   LowCardinality(String) COMMENT 'Mine type of the mine where the violation has been issued: Facility, Surface or Underground.',
    coal_metal_ind              LowCardinality(String) COMMENT 'Identifies if the record is for a Coal or Metal/Non-Metal mine.',
    contractor_id               String COMMENT 'Code identifying the contractor to whom the citation or order was issued. May contain null values if the contractor was not cited.',
    violation_issue_dt          Nullable(Date32) COMMENT 'Date the citation or order was issued by the MSHA inspector.',
    violation_occur_dt          Nullable(Date32) COMMENT 'Actual date of occurrence of the violation.',
    cal_yr                      Nullable(Int32) COMMENT 'Calendar year during which the citation/order was issued by the MSHA inspector.',
    cal_qtr                     Nullable(Int32) COMMENT 'Calendar Quarter of the date the citation or order was issued by the MSHA inspector.',
    fiscal_yr                   Nullable(Int32) COMMENT 'Fiscal Year of the date the citation or order was issued by the MSHA inspector. MSHA''s fiscal year begins October 1 and ends September 30.',
    fiscal_qtr                  Nullable(Int32) COMMENT 'Fiscal Quarter of the date the citation or order was issued by the MSHA inspector.',
    violation_issue_time        String COMMENT 'Time (24 hour) the citation or order was issued by the MSHA inspector.',
    sig_sub                     LowCardinality(String) COMMENT 'An indicator as to whether or not the gravity is determined by the inspector to be significant and substantial. If this is ''Y'', the inspector has indicated that based upon the particular facts surrounding the violation there exists a reasonable likelihood the hazard contributed to will result in an injury or illness of a reasonably serious nature.',
    section_of_act              LowCardinality(String) COMMENT 'Section of the Act under which the citation/order was issued. May contain null values.',
    part_section                String COMMENT 'Code of Federal Regulations: Part/section of Title 30 CFR violated in format PPSSSSSXXXX where (P) Part, (S) Section and (X) Suffix. Four-digit section numbers are expanded to five within one leading zero. May contain null values.',
    section_of_act_1            LowCardinality(String) COMMENT 'Primary Section of Act which gives the MSHA Inspector the authority to take the action specified by this Issuance. More than one type of action may be cited.',
    section_of_act_2            LowCardinality(String) COMMENT 'Secondary Section of Act which gives the MSHA Inspector the authority to take the action specified by this Issuance at Metal/Non-Metal mines only. More than one type of action may be cited.',
    cit_ord_safe                LowCardinality(String) COMMENT 'Specifies the type of Citation: Citation, Order, Safeguard, Written Notice or Notice.',
    orig_term_due_dt            Nullable(Date32) COMMENT 'Original date by which the cited condition was to be abated. Original time by which the cited condition was to be abated.',
    orig_term_due_time          String COMMENT 'Original time by which the cited condition was to be abated.',
    latest_term_due_dt          Nullable(Date32) COMMENT 'Date by which the conditions cited in the citation/order are to be abated. For Metal mines, this can be the termination due date to which the citation/order is extended.',
    latest_term_due_time        String COMMENT 'Time by which the conditions cited on the citation/order are to be abated.',
    termination_dt              Nullable(Date32) COMMENT 'Date on which the citation/order was terminated. May contain null values if citation has not yet been terminated.',
    termination_time            String COMMENT 'Time of day (24 hour) at which the citation/order was terminated. May contain null values if citation has not yet been terminated.',
    termination_type            LowCardinality(String) COMMENT 'Code identifying the type of termination: Issued, ReplacedByOrder or Terminated.',
    vacate_dt                   Nullable(Date32) COMMENT 'Date on which the citation/order was vacated. May contain null values if the violation was not vacated.',
    vacate_time                 LowCardinality(String) COMMENT 'Time of day (24 hour) at which the citation/order was vacated. May contain null values if the violation was not vacated.',
    initial_viol_no             String COMMENT 'This is the preceding citation record when there is a need to relate a citation to a previous one. For example this would apply when an order follows a citation. This relationship is needed to calculate the good faith reduction penalty points. May contain null values.',
    replaced_by_order_no        String COMMENT 'Order number which replaced the original citation. May contain null values if situation does not apply.',
    likelihood                  LowCardinality(String) COMMENT 'This is a measure of the seriousness of the violation being cited as measured by the likelihood of the occurrence of an accident: Highly, NoLikelihood, Occurred, Reasonably or Unlikely. May contain null values if situation does not apply.',
    inj_illness                 LowCardinality(String) COMMENT 'Value assigned to a violation for gravity of injury. Measure of seriousness of violation being cited as measured by severity of the injury or illness to persons if accident were to occur due to the conditions of the violation: Fatal, LostDays, NoLostDays or Permanent.',
    no_affected                 Nullable(Int64) COMMENT 'This is a measure of the number of persons affected or potentially affected by the conditions at the Mine due to the violation. Can be zero.',
    negligence                  LowCardinality(String) COMMENT 'Codes representing the degree of negligence that the Inspector assigned to the violator due to the violation: HighNegligence, LowNegligence, ModNegligence, NoNegligence or Reckless. A high degree of negligence is assigned when the operator was in a position to be aware of the condition that contributed to a dangerous situation and there were no mitigating circumstances, or if there are unique aggravating circumstances associated with the violation, such as repeated past violations of the same standard at the mine.',
    written_notice              LowCardinality(String) COMMENT 'Indicates if this citation is a result of a Miner or Agent notice of complaint to MSHA (written notice 103(g)): (''Y'' or ''N''). May contain null values.',
    enforcement_area            LowCardinality(String) COMMENT 'Specifies the enforcement areas affected by the violating condition or practice constitute a health hazard, safety hazard, both or other type of hazard. May contain null values.',
    special_assess              LowCardinality(String) COMMENT 'Specifies whether this citation has been designated for Special Assessment based on Special Assessment Review (Y or N).',
    primary_or_mill             LowCardinality(String) COMMENT 'A code indicating if the Violation was observed in the Primary Mine location or in an associated Mill (Metal/Non-Metal only). May contain null values.',
    right_to_conf_dt            Nullable(Date32) COMMENT 'Date the operator was advised of his right to a conference (Metal/Non-Metal only). May contain null values.',
    asmt_generated_ind          LowCardinality(String) COMMENT 'If the violator is an Operator or Contractor, the indicator is ''N''. If the violator is an Agent, the indicator is ''Y''. If the violator is a Miner, the indicator can be ''Y'' or ''N''. If none of the above, the indicator is ''?''.',
    final_order_issue_dt        Nullable(Date32) COMMENT 'Date that this assessment becomes a Final Order. This date is set when the Certified Return Receipt date (CRR) is set. Note that this can be a projected future date that is set as soon as the CRR is entered.',
    proposed_penalty            Nullable(Float64) COMMENT 'The original dollar value of the proposed penalty prior to any modifications such as those possibly resulting from a decision on a contested case.',
    amount_due                  Nullable(Float64) COMMENT 'The current dollar value of the proposed assessment, reflecting any modifications that have been made since it was originally assessed.',
    amount_paid                 Nullable(Float64) COMMENT 'The total dollar value of all payments applied to this proposed assessment to date.',
    bill_print_dt               Nullable(Date32) COMMENT 'Date the bill was printed. This date always represents the first time the bill was printed.',
    last_action_cd              LowCardinality(String) COMMENT 'Last action taken against this violation such as 1stDemandPrinted, BillingReady, ApprovedforTreasury and Proposed.',
    last_action_dt              Nullable(Date32) COMMENT 'Date the last action taken against this violation.',
    docket_no                   String COMMENT 'The Docket Number assigned by the Court to this group of Assessments being contested.',
    docket_status_cd            LowCardinality(String) COMMENT 'Denotes the current status of this docket: Approved (approved by the court) or Proposed (not yet been approved by the court).',
    contested_ind               LowCardinality(String) COMMENT 'Indicates if this violation has been assessed and is being contested (Y or N).',
    contested_dt                Nullable(Date32) COMMENT 'Date of the most recent docket status for this violation.',
    violator_violation_cnt      Nullable(Int64) COMMENT 'Total number of assessed violations for this violator at this time during the violation history period. Used in penalty calculation. Applies to an Operator or a Contractor.',
    violator_inspection_day_cnt Nullable(Int64) COMMENT 'Total number of inspections for this Operator at a mine during the violation history period. Used in penalty calculation. Does not apply to Contractor.'
)
ENGINE = MergeTree
ORDER BY (mine_id, violation_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
