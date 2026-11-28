-- Every live company on the UK register: Companies House's Free Company Data Product, the
-- snapshot at the end of last month, one row per company.
--
-- Name, number, type, status, registered office, incorporation date, SIC codes (the nature of
-- business), accounts and confirmation-statement dates, charges, and up to ten previous names.
-- "Live" means on the register - active, but also in liquidation, administration or being struck
-- off; dissolved companies leave the snapshot, so a company that closed is simply absent.
--
--     SELECT company_category, count() FROM companies_house_companies GROUP BY ALL ORDER BY 2 DESC
--
-- `company_number` joins companies_house_psc.company_number, and a corporate PSC's
-- `registration_number` is often one of these too. SIC codes are written as Companies House
-- writes them, code and description: '62012 - Business and domestic software development'.
--
-- Companies House, Free Company Data Product. Open Government Licence v3.0 / public register.
ATTACH TABLE datasets.companies_house_companies UUID '4b59244a-2324-567b-9347-1415ce542c9c'
(
    company_number String COMMENT 'Eight characters: digits for England and Wales, SC Scotland, NI Northern Ireland, OC/SO/NC LLPs, LP/SL/NL limited partnerships, FC/SF/NF overseas companies, ...',
    company_name String,
    company_category LowCardinality(String) COMMENT 'Private Limited Company, PRI/LTD BY GUAR/NSC (Private, limited by guarantee, no share capital), Limited Liability Partnership, ...',
    company_status LowCardinality(String) COMMENT 'Active, Active - Proposal to Strike off, Liquidation, In Administration, ...',
    country_of_origin LowCardinality(String) COMMENT 'United Kingdom, or the home country of an overseas company',
    incorporation_date Nullable(Date32),
    dissolution_date Nullable(Date32),
    reg_address_care_of String,
    reg_address_po_box String,
    reg_address_line_1 String,
    reg_address_line_2 String,
    reg_address_post_town String,
    reg_address_county String,
    reg_address_country LowCardinality(String),
    reg_address_postcode String,
    sic_codes Array(LowCardinality(String)) COMMENT 'Up to four, code and description',
    accounts_ref_day Nullable(UInt8) COMMENT 'Accounting reference date: day and month the financial year ends',
    accounts_ref_month Nullable(UInt8),
    accounts_next_due Nullable(Date32),
    accounts_last_made_up Nullable(Date32),
    accounts_category LowCardinality(String) COMMENT 'Type of the last accounts filed: MICRO ENTITY, TOTAL EXEMPTION FULL, DORMANT, FULL, GROUP, ...',
    returns_next_due Nullable(Date32) COMMENT 'Annual returns, replaced by confirmation statements in 2016',
    returns_last_made_up Nullable(Date32),
    confirmation_statement_next_due Nullable(Date32),
    confirmation_statement_last_made_up Nullable(Date32),
    mortgage_charges UInt32 COMMENT 'Charges (secured lending) ever registered',
    mortgages_outstanding UInt32,
    mortgages_part_satisfied UInt32,
    mortgages_satisfied UInt32,
    general_partners UInt32 COMMENT 'Limited partnerships',
    limited_partners UInt32,
    previous_names Array(String) COMMENT 'Up to ten, newest first',
    previous_name_dates Array(Nullable(Date32)) COMMENT 'When each previous name was changed from',
    snapshot_date Date COMMENT 'The snapshot''s date: the first of the month after it was compiled'
)
ENGINE = MergeTree
ORDER BY company_number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
