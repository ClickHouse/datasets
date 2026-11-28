-- People with significant control of UK companies, and registrable beneficial owners of overseas
-- entities that own UK property: Companies House's daily PSC snapshot, every record current and
-- ceased, one row per PSC per company.
--
-- A PSC is whoever ultimately owns or controls a company - more than 25% of the shares or votes,
-- the right to appoint the board, or significant influence - and since April 2016 every UK
-- company must name them. `kind` says what the PSC is:
--   individual-person-with-significant-control      a person
--   corporate-entity-person-with-significant-control a company (a "relevant legal entity"),
--                                                    with its registration in legal_form,
--                                                    place_registered, registration_number
--   legal-person-person-with-significant-control     a body with legal personality that is not
--                                                    a company: a government, a public body
--   super-secure-person-with-significant-control     a person whose details are suppressed for
--                                                    their protection; only the fact remains
--   individual- / corporate-entity- / legal-person- / super-secure-beneficial-owner
--                                                    the same four, for overseas entities (OE...)
--                                                    on the Register of Overseas Entities
--
-- `natures_of_control` holds Companies House's codes, e.g. ownership-of-shares-75-to-100-percent,
-- voting-rights-25-to-50-percent, right-to-appoint-and-remove-directors. A corporate PSC's
-- registration_number is often a UK company number, which is how ownership chains are followed:
--
--     SELECT company_number, name, registration_number FROM companies_house_psc
--     WHERE kind = 'corporate-entity-person-with-significant-control' AND ceased_on IS NULL
--
-- Individuals are published with their name, nationality, country of residence, month and year
-- of birth (never the day) and a correspondence address - by law, for the purpose of showing who
-- controls UK companies. The example queries aggregate; they do not look people up.
--
-- Companies House, PSC snapshot. Open Government Licence v3.0 / public register.
ATTACH TABLE datasets.companies_house_psc UUID 'fcb49b3b-0228-56e5-bc20-12092ce33aaa'
(
    company_number String COMMENT 'The company controlled; OE... for an overseas entity',
    psc_id String COMMENT 'Identifier of this PSC record, the last part of its API link',
    kind LowCardinality(String),
    name String,
    name_title LowCardinality(String),
    name_forename String,
    name_middle_name String,
    name_surname String,
    nationality LowCardinality(String),
    country_of_residence LowCardinality(String),
    birth_year Nullable(UInt16) COMMENT 'Individuals only; only month and year are published',
    birth_month Nullable(UInt8),
    notified_on Nullable(Date32) COMMENT 'When the company recorded the PSC; 2016-04-06 for those in place when the regime began',
    ceased_on Nullable(Date32) COMMENT 'When the PSC stopped being one; NULL if current',
    natures_of_control Array(LowCardinality(String)),
    address_premises String COMMENT 'Correspondence address (individuals), registered office (entities)',
    address_line_1 String,
    address_line_2 String,
    address_locality String,
    address_region String,
    address_postal_code String,
    address_country LowCardinality(String),
    address_care_of String,
    address_po_box String,
    legal_form String COMMENT 'Entities: e.g. Private Limited Company, Limited Partnership',
    legal_authority String COMMENT 'Entities: the law it is formed under, e.g. Companies Act 2006',
    place_registered String COMMENT 'Entities: the register it is on, e.g. Companies House, Registrar of Companies Jersey',
    country_registered String,
    registration_number String COMMENT 'Entities: its number on that register - for a UK company, its company number',
    principal_office_premises String COMMENT 'Beneficial owners: principal office address',
    principal_office_line_1 String,
    principal_office_line_2 String,
    principal_office_locality String,
    principal_office_region String,
    principal_office_postal_code String,
    principal_office_country LowCardinality(String),
    is_sanctioned Nullable(Bool) COMMENT 'Beneficial owners: whether the owner is a designated person under UK sanctions',
    ceased Bool COMMENT 'Ceased, either by date or, for super-secure records, by flag',
    identity_verified_on Nullable(Date32) COMMENT 'Identity verification under the Economic Crime and Corporate Transparency Act',
    verification_start_on Nullable(Date32),
    verification_end_on Nullable(Date32) COMMENT 'NULL when open-ended',
    verification_statement_date Nullable(Date32),
    verification_statement_due_on Nullable(Date32),
    verified_by_acsp String COMMENT 'The authorised corporate service provider that verified the identity, if one did',
    acsp_supervisory_bodies Array(String) COMMENT 'That provider''s anti-money-laundering supervisors',
    notifications_id String COMMENT 'Companies House''s identifier for the PSC across its records; the same person or entity controlling several companies often shares one',
    snapshot_date Date COMMENT 'The day of the snapshot this row came from'
)
ENGINE = MergeTree
ORDER BY (company_number, psc_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
