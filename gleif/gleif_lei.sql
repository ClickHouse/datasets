-- Every Legal Entity Identifier ever issued: 3.5 million legal entities - companies, funds,
-- branches, governments, sole traders - with their legal name, addresses, legal form, status and
-- the business register they are in. One row per LEI, from GLEIF's golden copy.
--
--     SELECT lei, legal_name, legal_country, entity_status, registration_status
--     FROM datasets.gleif_lei WHERE legal_name ILIKE '%deutsche bank%'
--
-- An LEI is a 20-character ISO 17442 code a company needs to trade securities or derivatives in
-- most jurisdictions, so the index is the closest thing there is to a world register of companies
-- active in finance. entity_status says whether the entity still exists; registration_status
-- whether its record is kept up to date (LAPSED: the annual renewal was not paid, which says
-- nothing about the entity). Ownership is in gleif_relationships, other identifiers (ISIN, BIC,
-- OpenCorporates) in gleif_lei_mappings.
--
-- The CSV edition of the golden copy keeps at most five of each repeated element (other names,
-- addresses, events, successors), so a few thousand entities have more than these arrays hold.
--
-- GLEIF golden copy, CC0 1.0.
ATTACH TABLE datasets.gleif_lei UUID '491a1723-79b7-592e-893c-7a14f4328d75'
(
    lei String COMMENT 'The Legal Entity Identifier, 20 characters',
    legal_name String,
    legal_name_lang LowCardinality(String) COMMENT 'Language of the legal name (xml:lang)',
    other_names Array(Tuple(name String, lang String, type String)) COMMENT 'Other and transliterated names: PREVIOUS_LEGAL_NAME, TRADING_OR_OPERATING_NAME, ALTERNATIVE_LANGUAGE_LEGAL_NAME, AUTO_ASCII_TRANSLITERATED_LEGAL_NAME, ...',
    legal_address_line String COMMENT 'FirstAddressLine of the legal (registered) address',
    legal_address_number String,
    legal_address_number_within_building String,
    legal_address_mail_routing String,
    legal_address_additional_lines Array(String),
    legal_city String,
    legal_region LowCardinality(String) COMMENT 'ISO 3166-2 subdivision, e.g. US-DE',
    legal_country LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2',
    legal_postal_code String,
    legal_address_lang LowCardinality(String),
    hq_address_line String COMMENT 'FirstAddressLine of the headquarters address',
    hq_address_number String,
    hq_address_number_within_building String,
    hq_address_mail_routing String,
    hq_address_additional_lines Array(String),
    hq_city String,
    hq_region LowCardinality(String),
    hq_country LowCardinality(String),
    hq_postal_code String,
    hq_address_lang LowCardinality(String),
    other_addresses Array(Tuple(type String, lang String, line String, number String, number_within_building String, mail_routing String, additional_lines Array(String), city String, region String, country String, postal_code String)) COMMENT 'Other and transliterated addresses; type says which',
    registration_authority_id LowCardinality(String) COMMENT 'GLEIF RA code of the business register the entity is in, e.g. RA000665 (SEC EDGAR)',
    other_registration_authority_id String,
    registration_authority_entity_id String COMMENT 'The entity''s number in that register',
    legal_jurisdiction LowCardinality(String) COMMENT 'ISO 3166 country or subdivision whose law the entity is formed under',
    entity_category LowCardinality(String) COMMENT 'GENERAL, FUND, BRANCH, SOLE_PROPRIETOR, RESIDENT_GOVERNMENT_ENTITY, INTERNATIONAL_ORGANIZATION',
    entity_sub_category LowCardinality(String),
    legal_form_code LowCardinality(String) COMMENT 'ISO 20275 Entity Legal Form code; 8888 means other_legal_form is free text',
    other_legal_form String,
    associated_entity_type LowCardinality(String),
    associated_lei String,
    associated_entity_name String,
    entity_status LowCardinality(String) COMMENT 'ACTIVE or INACTIVE (the entity has ceased to exist)',
    entity_creation_date Nullable(Date32) COMMENT 'NULL when missing. Goes back past 1900; 0001-01-01 and 1000-01-01 are placeholders some registers use',
    entity_creation_date_text String COMMENT 'The creation date as published, YYYY-MM-DD, for ClickHouse versions whose Date32 starts at 1900',
    entity_expiration_date Nullable(DateTime64(3, 'UTC')),
    entity_expiration_reason LowCardinality(String),
    successors Array(Tuple(lei String, name String)),
    events Array(Tuple(type String, status String, group_type String, group_id String, group_sequence_no String, effective_date Nullable(DateTime64(3, 'UTC')), recorded_date Nullable(DateTime64(3, 'UTC')), validation_documents String, validation_reference String)) COMMENT 'Legal entity events: mergers, name changes, liquidations, ...',
    initial_registration_date Nullable(DateTime64(3, 'UTC')) COMMENT 'When the LEI was issued',
    last_update_date Nullable(DateTime64(3, 'UTC')),
    registration_status LowCardinality(String) COMMENT 'ISSUED, LAPSED, RETIRED, MERGED, ANNULLED, DUPLICATE, PENDING_TRANSFER, PENDING_ARCHIVAL',
    next_renewal_date Nullable(DateTime64(3, 'UTC')),
    managing_lou LowCardinality(String) COMMENT 'LEI of the issuing organisation that manages the record',
    validation_sources LowCardinality(String) COMMENT 'FULLY_CORROBORATED, PARTIALLY_CORROBORATED, ENTITY_SUPPLIED_ONLY, PENDING',
    validation_authority_id LowCardinality(String),
    other_validation_authority_id String,
    validation_authority_entity_id String,
    other_validation_authorities Array(Tuple(id String, other_id String, entity_id String)),
    conformity_flag LowCardinality(String) COMMENT 'CONFORMING, NON_CONFORMING, NOT_APPLICABLE or empty: whether the record meets GLEIF''s data quality rules',
    publish_date DateTime('UTC') COMMENT 'The golden copy this row came from'
)
ENGINE = MergeTree
ORDER BY lei
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
