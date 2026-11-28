-- The two million nodes of ICIJ's Offshore Leaks Database: offshore companies, foundations and
-- trusts (entity), the people and companies behind them (officer), the law firms and agents that
-- set them up (intermediary), addresses (address), and a few thousand records from corporate
-- registries (other) - from the Offshore Leaks (2013), Bahamas Leaks (2016), Panama Papers (2016),
-- Paradise Papers (2017) and Pandora Papers (2021).
--
--     SELECT node_type, name, countries, jurisdiction_description, leak
--     FROM datasets.icij_offshore_leaks_nodes WHERE name ILIKE '%mossack%'
--
-- Edges are in icij_offshore_leaks_relationships (officer_of, intermediary_of,
-- registered_address, same_name_as, ...), joined on node_id. A node with two labels in ICIJ's
-- graph - 1,139 are both officer and intermediary - has a row for each; the key is
-- (node_id, node_type).
--
-- ICIJ notes that there are legitimate uses for offshore companies and trusts, and that the
-- database does not suggest that the people and companies in it have broken the law.
--
-- ICIJ Offshore Leaks Database: the database under the Open Database License 1.0, its contents
-- under CC BY-SA 3.0. Cite the International Consortium of Investigative Journalists.
ATTACH TABLE datasets.icij_offshore_leaks_nodes UUID '5ac1c973-4306-551f-8411-13a0b3acfe6c'
(
    node_id UInt64 COMMENT 'ICIJ node id; also the id in offshoreleaks.icij.org/nodes/<node_id>',
    node_type LowCardinality(String) COMMENT 'entity, officer, intermediary, address or other: which CSV the row came from',
    name String COMMENT 'Company, person or firm name; for addresses mostly empty',
    original_name String COMMENT 'entity: the name as registered, where it differs',
    former_name String COMMENT 'entity',
    jurisdiction LowCardinality(String) COMMENT 'entity, other: code of the jurisdiction of incorporation (BVI, SAM, PMA, ...)',
    jurisdiction_description LowCardinality(String) COMMENT 'entity, other: e.g. British Virgin Islands',
    company_type LowCardinality(String) COMMENT 'entity: e.g. Business Company Limited by Shares',
    other_type LowCardinality(String) COMMENT 'other: the type column of nodes-others.csv, e.g. LIMITED LIABILITY COMPANY',
    address String COMMENT 'address: the address; entity, intermediary: the registered or contact address',
    internal_id String COMMENT 'entity, intermediary: the id in the leaked system',
    incorporation_date Nullable(Date32),
    inactivation_date Nullable(Date32) COMMENT 'entity',
    struck_off_date Nullable(Date32) COMMENT 'entity, other: struck off the register for not paying its fees',
    dorm_date Nullable(Date32) COMMENT 'entity: became dormant',
    closed_date Nullable(Date32) COMMENT 'other',
    status LowCardinality(String) COMMENT 'entity: Active, Defaulted, Dissolved, Struck / Defunct / Deregistered, ...; intermediary: ACTIVE, SUSPENDED, ...',
    service_provider LowCardinality(String) COMMENT 'entity: the offshore law firm whose files it came from (Mossack Fonseca, Appleby, Trident Trust, ...)',
    ibc_ruc String COMMENT 'entity: Panamanian RUC or IBC registration number',
    country_codes Array(LowCardinality(String)) COMMENT 'ISO 3166-1 alpha-3 codes of the countries linked to the node',
    countries Array(String),
    source_id LowCardinality(String) COMMENT 'The leak and, for the later ones, the provider or registry: Panama Papers, Pandora Papers - Trident Trust, Paradise Papers - Appleby, ...',
    leak LowCardinality(String) COMMENT 'The leak alone: Offshore Leaks, Bahamas Leaks, Panama Papers, Paradise Papers, Pandora Papers',
    valid_until LowCardinality(String) COMMENT 'How current the leak''s data is, in ICIJ''s words',
    note String
)
ENGINE = MergeTree
ORDER BY (node_id, node_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
