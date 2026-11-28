-- Every entity that has ever filed with the SEC, as the SEC describes it today: name, former names
-- with their dates, industry, addresses, state of incorporation, tickers and exchanges.
--
-- From the SEC's nightly bulk export of its submissions API (submissions.zip), one JSON file per
-- CIK - about a million of them, of which most are individuals and small entities that filed a
-- Form D or a Form 4 once. Rebuilt whenever the SEC publishes a new export.
--
-- former_names is what makes the CIK the identifier and the name an attribute: Apple is
-- 'Apple Inc.' now and was 'APPLE INC' until 2019 and 'APPLE COMPUTER INC' until 2007, and
-- sec_edgar_filings.company carries whichever was current when each filing was made.
--
--     SELECT name, former_names FROM sec_edgar_companies WHERE cik = 320193
--
-- tickers and exchanges are parallel arrays, current listings only; a delisted company has none.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_companies UUID 'e081e94f-a9f6-542c-a84c-32afd3459a75'
(
    cik UInt32 COMMENT 'Central Index Key; joins every cik and issuer_cik in this dataset',
    name String COMMENT 'The current name',
    entity_type LowCardinality(String) COMMENT 'operating, other, investment, individual, ...',
    sic LowCardinality(String) COMMENT 'Standard Industrial Classification code; empty for most non-companies',
    sic_description LowCardinality(String),
    owner_org LowCardinality(String) COMMENT 'The SEC office that reviews this filer''s filings',
    insider_transactions_as_owner Bool COMMENT 'Has filed Forms 3/4/5 as an insider',
    insider_transactions_as_issuer Bool COMMENT 'Has insiders who file Forms 3/4/5 about it',
    tickers Array(String) COMMENT 'Current tickers, parallel to exchanges',
    exchanges Array(String) COMMENT 'Nasdaq, NYSE, OTC, CBOE, ... parallel to tickers; empty strings where the SEC has none',
    ein String COMMENT 'IRS employer identification number',
    lei String COMMENT 'Legal Entity Identifier, where given',
    description String,
    website String,
    investor_website String,
    category String COMMENT 'Filer status: Large accelerated filer, Non-accelerated filer, Smaller reporting company, ... (several joined with <br>)',
    fiscal_year_end String COMMENT 'MMDD',
    state_of_incorporation LowCardinality(String),
    state_of_incorporation_description LowCardinality(String),
    business_street1 String,
    business_street2 String,
    business_city String,
    business_state_or_country LowCardinality(String),
    business_zipcode String,
    business_state_or_country_description LowCardinality(String),
    business_is_foreign Bool,
    business_country LowCardinality(String),
    mailing_street1 String,
    mailing_street2 String,
    mailing_city String,
    mailing_state_or_country LowCardinality(String),
    mailing_zipcode String,
    mailing_state_or_country_description LowCardinality(String),
    mailing_is_foreign Bool,
    mailing_country LowCardinality(String),
    phone String,
    flags String,
    former_names Array(Tuple(name String, from Nullable(Date32), to Nullable(Date32))) COMMENT 'Every earlier name, newest first, with the dates it was in use',
    filings UInt64 COMMENT 'How many filings the SEC lists for this CIK',
    last_filed Nullable(Date32) COMMENT 'The most recent of them'
)
ENGINE = MergeTree
ORDER BY cik
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
