-- What each Form D is offering: the industry, the kind of security, the exemption claimed, how
-- much is being raised, how much has been sold, to how many investors, and what the
-- intermediaries were paid.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_formd_offerings UUID '889260da-5136-511b-86ed-ffebd44b52a7'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from: ''2026q1'' for 2026q1_d.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    industry_group_type LowCardinality(String) COMMENT 'The issuer''s industry as ticked on the form; Pooled Investment Fund is the biggest group',
    investment_fund_type LowCardinality(String),
    is_40_act Nullable(Bool),
    revenue_range LowCardinality(String),
    aggregate_net_asset_value_range LowCardinality(String),
    federal_exemptions_items_list String COMMENT 'Comma-separated exemptions claimed: 06b and 06c are Rule 506(b) and 506(c), 3C and 3C.1/3C.7 the Investment Company Act exclusions',
    is_amendment Nullable(Bool),
    previous_accession_number String,
    sale_date Nullable(Date32),
    yet_to_occur Nullable(Bool),
    more_than_one_year Nullable(Bool),
    is_equity_type Nullable(Bool),
    is_debt_type Nullable(Bool),
    is_option_to_acquire_type Nullable(Bool),
    is_security_to_be_acquired_type Nullable(Bool),
    is_pooled_investment_fund_type Nullable(Bool),
    is_tenant_in_common_type Nullable(Bool),
    is_mineral_property_type Nullable(Bool),
    is_other_type Nullable(Bool),
    description_of_other_type String,
    is_business_combination_trans Nullable(Bool),
    bus_comb_clarification_of_resp String,
    minimum_investment_accepted Nullable(Float64),
    over100_recipient_flag Nullable(Bool),
    total_offering_amount Nullable(Float64) COMMENT 'Dollars; NULL when the filer wrote Indefinite (see total_offering_amount_raw)',
    total_offering_amount_raw String COMMENT 'As filed: a number or the word Indefinite',
    total_amount_sold Nullable(Float64),
    total_remaining Nullable(Float64),
    total_remaining_raw String COMMENT 'As filed: a number or the word Indefinite',
    sales_amt_clarification_of_resp String,
    has_non_accredited_investors Nullable(Bool),
    number_non_accredited_investors Nullable(Int64),
    total_number_already_invested Nullable(Int64),
    sales_comm_dollar_amount Nullable(Float64),
    sales_comm_is_estimate Nullable(Bool),
    finders_fee_dollar_amount Nullable(Float64),
    finders_fee_is_estimate Nullable(Bool),
    finder_fee_clarification_of_resp String,
    gross_proceeds_used_dollar_amount Nullable(Float64),
    gross_proceeds_used_is_estimate Nullable(Bool),
    gross_proceeds_used_clar_of_resp String,
    authorized_representative Nullable(Bool)
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
