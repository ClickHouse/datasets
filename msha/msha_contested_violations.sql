-- MSHA Contested Violations: assessed violations since 2000 whose contest the Federal Mine Safety
-- and Health Review Commission accepted, tracked through the hearing to a decision, with the
-- original and the decided penalty, gravity, negligence and citation type side by side - so the
-- effect of litigation on each violation can be read straight off a row.
--
-- issuing_field_office is not in MSHA's definition file; it is a column the file has and the
-- definition does not describe.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/ContestedViolations.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_contested_violations UUID '3044c4c2-e9f0-5e55-9b12-6ad71221efe9'
(
    citation_no                  String COMMENT 'Preassigned citation/order/safeguard number of the initial action.',
    citation_issue_dt            Nullable(Date32) COMMENT 'Date the citation/order was issued.',
    mine_id                      String COMMENT 'Mine ID of the mine where the citation/order was issued.',
    mine_name                    String COMMENT 'Name of the mine where the citation/order was issued.',
    contest_dt                   Nullable(Date32) COMMENT 'Date the Hearing Request was received at the Assessments office.',
    docket_no                    String COMMENT 'The Docket Number assigned by the Court to this group of Assessments being contested.',
    assess_type_code             LowCardinality(String) COMMENT 'Special Assessment Codes: DiscriminationDocket, Regular, Single or Special.',
    docket_decision_by_code      LowCardinality(String) COMMENT 'Code specifying what entity make this decision: ALJ, Commission, CourtOfAppeals, DistrictCourt or Other.',
    judge_first_name             LowCardinality(String) COMMENT 'First name of the judge who made the decision.',
    judge_last_name              LowCardinality(String) COMMENT 'Last name of the judge who made the decision.',
    petition_due_dt              Nullable(Date32) COMMENT 'Date the petition is due to be filed with the Commission.',
    petition_extension_dt        Nullable(Date32) COMMENT 'Date granted as the new petition file date because of a petition for extension.',
    petition_filed_dt            Nullable(Date32) COMMENT 'Date the CLR/Solicitor filed the petition with the Commission.',
    docket_decision_type_code    LowCardinality(String) COMMENT 'Docket Decision Type Code: Default, DefaultDistrictCourt, Dismissal, Prevail, Settlement, Vacate or Withdrawal.',
    decision_dt                  Nullable(Date32) COMMENT 'Date this decision was made for the contested assessment.',
    proposed_penalty_amt         Nullable(Float64) COMMENT 'The proposed assessment amount when the citation/order was contested. Format is xxxxxxxxx.xx (9.2)',
    decision_penalty_amt         Nullable(Float64) COMMENT 'The proposed assessment amount after the decision. Format is xxxxxxxxx.xx (9.2)',
    mine_act_section_code        LowCardinality(String) COMMENT 'The specific section of the Federal Mine Safety and Health Act which was violated and resulted in an inspector issuing a citation.',
    cfr_standard_code            String COMMENT 'Unique code for the Title 30 CFR Part.',
    original_citation_type_code  LowCardinality(String) COMMENT 'Specifies the type of issuance that was issued: Citation, Notice, Order or Safeguard.',
    decision_citation_type_code  LowCardinality(String) COMMENT 'Specifies the type of issuance when the contest was decided: Citation, Notice, Order or Safeguard.',
    original_primary_action_code LowCardinality(String) COMMENT 'Primary Section of Act when the issuance was contested.',
    decision_primary_action_code LowCardinality(String) COMMENT 'Primary Section of Act when the contest was decided.',
    original_sig_sub_ind         LowCardinality(String) COMMENT 'Significant and Substantial indicator when the issuance was contested: Y or N.',
    decision_sig_sub_ind         LowCardinality(String) COMMENT 'Significant and Substantial indicator when the contest was decided: Y or N.',
    original_gravity_likelihood  LowCardinality(String) COMMENT 'Likelihood of Occurrence designation when the issuance was contested: Highly, NoLikelihood, Occurred, Reasonably or Unlikely.',
    decision_gravity_likelihood  LowCardinality(String) COMMENT 'Likelihood of Occurrence designation when the contest was decided: Highly, NoLikelihood, Occurred, Reasonably or Unlikely.',
    original_gravity_persons     Nullable(Int64) COMMENT 'The count of the number of people affected by the event triggering the issuance when the issuance was contested.',
    decision_gravity_persons     Nullable(Int64) COMMENT 'The count of the number of people affected by the event triggering the issuance when the contest was decided.',
    original_gravity_injury      LowCardinality(String) COMMENT 'Injury/illness designation when the issuance was contested: Fatal, LostDays, NoLostDays or Permanent.',
    decision_gravity_injury      LowCardinality(String) COMMENT 'Injury/illness designation when the contest was decided: Fatal, LostDays, NoLostDays or Permanent.',
    original_negligence          LowCardinality(String) COMMENT 'Negligence designation when the issuance was contested: HighNegligence, LowNegligence, ModNegligence, NoNegligence or Reckless.',
    decision_negligence          LowCardinality(String) COMMENT 'Negligence designation when the contest was decided: HighNegligence, LowNegligence, ModNegligence, NoNegligence or Reckless.',
    issuing_program_area         LowCardinality(String) COMMENT 'Program area of the issuing Authorized Representative (AR): Coal or M/NM.',
    issuing_district             LowCardinality(String) COMMENT 'District office code for the issuing Authorized Representative.',
    issuing_field_office         LowCardinality(String),
    msha_rep_program_area_code   LowCardinality(String) COMMENT 'Program area code for the CLR or Solicitor responsible for this docket: Coal, M/NM or SOL.',
    msha_rep_office_code         LowCardinality(String) COMMENT 'District office of the CLR assigned to the docket or region/branch of the Solicitor assigned.',
    msha_rep_office_name         LowCardinality(String) COMMENT 'District office name of the CLR assigned to the docket or region/branch of the Solicitor assigned.'
)
ENGINE = MergeTree
ORDER BY (mine_id, citation_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
