-- Ownership reports (Form 323 and 323-E): one row per report, 133,026. Only the report-level flags
-- and the licensee's FRN: the licensee's name (lic_name, often a person's) is not loaded, nor are
-- the tables that name the owners, officers and directors.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_ownership_report UUID '976c8478-7221-54ed-a335-ffeeef8284a4'
(
    application_id Int32,                            -- int, NOT NULL: A unique number assigned by the system
    accurate_date Nullable(Date32),                  -- datetime
    non_attributable_ind LowCardinality(String),     -- char(1): Non Attributable Interest Indicator
    attributable_ind LowCardinality(String),         -- char(1): Attributable Interest Indicator
    related_ind LowCardinality(String),              -- char(1): Related Indicator
    exemption_ind LowCardinality(String),            -- char(1): Exemption Indicator
    owner_type LowCardinality(String),               -- varchar(5): The owner may be a sole proprietorship S, not-for-profit corporation N, limited partnership L, for-profit corporation C, general...
    entity_control_ind LowCardinality(String),       -- char(1): Governing board under control by another entity Indicator
    separate_form_ind LowCardinality(String),        -- char(1): Separate Form Indicator
    attrib_exemption_ind LowCardinality(String),     -- char(1)
    capitalization_na LowCardinality(String),        -- char(1)
    contract_info_na LowCardinality(String),         -- char(1)
    individuals_related_ind LowCardinality(String),  -- char(1)
    lic_frn String,                                  -- varchar(10)
    org_chart_na LowCardinality(String),             -- char(1)
    respondent_nature_flg LowCardinality(String),    -- char(3)
    resp_interests_na LowCardinality(String),        -- char(1)
    last_update_date Nullable(Date32),               -- datetime: The date this record was last updated.
    snapshot_date Date                               -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY application_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
