-- Everything OpenSanctions knows, one fact per row: entity X has property P with value V,
-- according to source dataset D, first seen on F and last seen on L. 38 million statements about
-- the 3.9 million sanctioned companies and people, politically exposed persons, criminals,
-- vessels and crypto wallets of OpenSanctions' default collection, from about 500 sources.
--
--     SELECT dataset, prop, value, first_seen
--     FROM datasets.opensanctions_statements WHERE canonical_id = 'Q7747' ORDER BY prop
--
-- canonical_id is the merged entity (opensanctions_entities.id); entity_id is the id that one
-- source gave it. The same value asserted by three sources is three statements, so a count of
-- sources behind a fact is a count of rows. Relationships are entities too (schema Ownership,
-- Directorship, Family, Sanction, Occupancy, ...) whose properties name the entities they link.
--
-- first_seen is tracked since July 2021 (earlier dates come from older sources); a statement that
-- stops being seen is dropped from the export, so this is current data with its age, not history.
--
-- OpenSanctions, CC BY-NC 4.0: free for non-commercial use; businesses need a licence from
-- OpenSanctions. Redistributed under the same terms; see opensanctions/LICENSE-opensanctions.txt.
ATTACH TABLE datasets.opensanctions_statements UUID '22381981-5569-5175-ab86-b9d79eb81737'
(
    canonical_id String COMMENT 'The merged entity: NK-... for an OpenSanctions cluster, Q... for one matched to Wikidata, else the source id',
    entity_id String COMMENT 'The id in the source dataset, e.g. ofac-12345',
    prop LowCardinality(String) COMMENT 'FollowTheMoney property: name, birthDate, nationality, leiCode, ownershipOwner, ...',
    prop_type LowCardinality(String) COMMENT 'Property type: name, date, country, identifier, entity (a reference to another canonical id), ...',
    schema LowCardinality(String) COMMENT 'FollowTheMoney schema the source gave the entity: Person, Company, Sanction, Ownership, ...',
    value String COMMENT 'Cleaned value; for prop_type entity, the canonical id of the referenced entity',
    dataset LowCardinality(String) COMMENT 'Source dataset (opensanctions_datasets.name), e.g. us_ofac_sdn, eu_fsf, wd_peps',
    origin LowCardinality(String) COMMENT 'Within the source, where the value came from when not the list itself: inferred, patch, analyst, an LLM used to extract it, ...',
    lang LowCardinality(String) COMMENT 'ISO 639-3 language of the value, where known',
    original_value String COMMENT 'The value before cleaning, where it differs: an unparsed date, a country name rather than its code',
    external Bool COMMENT 'From an enrichment source rather than a list; false throughout the default collection',
    first_seen DateTime('UTC'),
    last_seen DateTime('UTC'),
    id String COMMENT 'Statement id (SHA-1)'
)
ENGINE = MergeTree
ORDER BY (canonical_id, prop, dataset)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
