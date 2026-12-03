-- The 3.9 million merged entities of OpenSanctions' default collection, one row each, with all
-- their properties: sanctioned people and companies, politically exposed persons and their
-- relatives, wanted criminals, vessels, aircraft, crypto wallets - and the relationship entities
-- that link them (Ownership, Directorship, Family, Sanction, Occupancy, ...).
--
--     SELECT caption, schema, properties['country'], properties['topics'], datasets
--     FROM datasets.opensanctions_entities WHERE has(properties['leiCode'], '7LTWFZYICNSX8D621K86')
--
-- target is true for an entity that is itself a subject of a list - sanctioned, wanted,
-- politically exposed - and false for the people and companies around them. properties holds
-- every FollowTheMoney property as an array of values; topics (sanction, role.pep, crime, ...)
-- say why an entity is listed. The per-source statements behind each value are in
-- opensanctions_statements.
--
-- OpenSanctions, CC BY-NC 4.0: free for non-commercial use; businesses need a license from
-- OpenSanctions. Redistributed under the same terms; see opensanctions/LICENSE-opensanctions.txt.
ATTACH TABLE datasets.opensanctions_entities UUID 'd8ce7792-ab22-54f4-89b9-bac138fd1662'
(
    id String COMMENT 'Canonical id: NK-... for an OpenSanctions cluster, Q... when matched to Wikidata, else the source id',
    schema LowCardinality(String) COMMENT 'FollowTheMoney schema: Person, Company, Organization, LegalEntity, Vessel, Sanction, Ownership, ...',
    caption String COMMENT 'Display name',
    target Bool COMMENT 'A subject of a list (sanctioned, wanted, PEP, ...) rather than a related entity',
    datasets Array(LowCardinality(String)) COMMENT 'Source datasets that contributed to it (opensanctions_datasets.name)',
    referents Array(String) COMMENT 'The source entity ids merged into it',
    origins Array(LowCardinality(String)) COMMENT 'Non-list origins of some of its values: inferred, patch, analyst, ...',
    first_seen DateTime('UTC'),
    last_seen DateTime('UTC'),
    last_change DateTime('UTC') COMMENT 'When any of its values last changed',
    properties Map(LowCardinality(String), Array(String)) COMMENT 'FollowTheMoney properties: name, alias, birthDate, nationality, country, topics, leiCode, registrationNumber, ...'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
