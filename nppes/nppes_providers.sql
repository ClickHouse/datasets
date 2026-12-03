-- Every National Provider Identifier ever issued: the US registry of health care providers -
-- physicians, nurses, pharmacists, therapists, and the hospitals, clinics, pharmacies, labs and
-- suppliers they work for. One row per NPI, as of the newest weekly update.
--
-- An NPI is required of anyone who bills a US health plan electronically, so the registry is
-- close to a census of who provides care in the US and where: name, credential, practice and
-- mailing address, specialties (taxonomy codes) with the state license behind each, and for
-- organisations the official who signed for them. Deactivated NPIs are kept with nothing but
-- their deactivation date, as CMS publishes them.
--
-- CMS's file has 330 columns, most of them fifteen taxonomy slots and fifty "other identifier"
-- slots. Each group is kept here as parallel arrays of the filled slots: taxonomy_codes[i] goes
-- with taxonomy_licenses[i], taxonomy_license_states[i], taxonomy_primary[i] and
-- taxonomy_groups[i]. `primary_taxonomy` is the one marked primary.
--
--     SELECT practice_state, count() FROM nppes_providers
--     WHERE primary_taxonomy = '207RC0000X' GROUP BY ALL ORDER BY 2 DESC   -- cardiologists
--
-- CMS masks Social Security, ITIN and EIN numbers that providers typed into identifier fields
-- ($$$$$$$$$, *********, =========) and suppresses EINs and parent TINs altogether.
--
-- CMS NPPES Data Dissemination. Public domain (US government work, CMS-6060-N).
ATTACH TABLE datasets.nppes_providers UUID '184744b3-361e-5915-aadb-56e3c6070bd8'
(
    npi UInt64 COMMENT 'National Provider Identifier: ten digits, the last a Luhn check digit',
    entity_type LowCardinality(String) COMMENT 'Individual or Organization; empty for a deactivated NPI',
    replacement_npi Nullable(UInt64),
    ein String COMMENT 'Suppressed by CMS: empty, or <UNAVAIL> for organisations',
    organization_name String COMMENT 'Legal business name, for an organisation',
    last_name String,
    first_name String,
    middle_name String,
    name_prefix LowCardinality(String),
    name_suffix LowCardinality(String),
    credential String COMMENT 'As the provider wrote it: MD, M.D., RN, DDS, ...',
    other_organization_name String,
    other_organization_name_type LowCardinality(String),
    other_last_name String,
    other_first_name String,
    other_middle_name String,
    other_name_prefix LowCardinality(String),
    other_name_suffix LowCardinality(String),
    other_credential String,
    other_last_name_type LowCardinality(String),
    mailing_address_1 String,
    mailing_address_2 String,
    mailing_city String,
    mailing_state LowCardinality(String),
    mailing_postal_code String,
    mailing_country LowCardinality(String),
    mailing_phone String,
    mailing_fax String,
    practice_address_1 String COMMENT 'Primary practice location',
    practice_address_2 String,
    practice_city String,
    practice_state LowCardinality(String),
    practice_postal_code String COMMENT 'Five or nine digits for US addresses',
    practice_country LowCardinality(String),
    practice_phone String,
    practice_fax String,
    enumeration_date Nullable(Date) COMMENT 'When the NPI was issued',
    last_update_date Nullable(Date),
    deactivation_date Nullable(Date),
    reactivation_date Nullable(Date),
    sex LowCardinality(String) COMMENT 'M, F, U or X (undisclosed); individuals only',
    authorized_official_last_name String COMMENT 'Organisations: the person who signed the application',
    authorized_official_first_name String,
    authorized_official_middle_name String,
    authorized_official_title String,
    authorized_official_phone String,
    authorized_official_name_prefix LowCardinality(String),
    authorized_official_name_suffix LowCardinality(String),
    authorized_official_credential String,
    taxonomy_codes Array(LowCardinality(String)) COMMENT 'Health care provider taxonomy codes (NUCC code set), up to fifteen',
    taxonomy_licenses Array(String) COMMENT 'State license number for each taxonomy',
    taxonomy_license_states Array(LowCardinality(String)),
    taxonomy_primary Array(LowCardinality(String)) COMMENT 'Y for the primary taxonomy, N, or X not answered',
    taxonomy_groups Array(LowCardinality(String)) COMMENT '193200000X multi-specialty or 193400000X single-specialty group, for group members',
    primary_taxonomy LowCardinality(String) COMMENT 'The taxonomy marked primary, or the only one',
    other_ids Array(String) COMMENT 'Other provider identifiers (Medicaid and plan IDs), up to fifty',
    other_id_types Array(LowCardinality(String)) COMMENT '01 other, 05 Medicaid',
    other_id_states Array(LowCardinality(String)),
    other_id_issuers Array(String),
    is_sole_proprietor LowCardinality(String) COMMENT 'Y or N; individuals',
    is_organization_subpart LowCardinality(String) COMMENT 'Y, N or X; organisations',
    parent_organization_name String COMMENT 'For a subpart, the legal business name of its parent',
    parent_organization_tin String COMMENT 'Suppressed by CMS: empty, or <UNAVAIL> for subparts',
    certification_date Nullable(Date) COMMENT 'When the provider last certified the record',
    source_file LowCardinality(String) COMMENT 'The CMS file the record came from: the monthly file, or the weekly one that updated it'
)
ENGINE = MergeTree
ORDER BY npi
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
