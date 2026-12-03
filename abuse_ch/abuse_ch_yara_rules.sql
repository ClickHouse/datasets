-- The YARA rules shared on abuse.ch's YARAhub and run by YARAify: one row per rule, with its full
-- source, the metadata its author gave it, and the licence its author chose.
--
--     SELECT license, count() AS rules, uniqExact(author) AS authors
--     FROM datasets.abuse_ch_yara_rules GROUP BY license ORDER BY rules DESC
--
-- **Each rule has its own licence**, in `license` (YARAhub's required `yarahub_license` field):
-- most are CC0 1.0 or CC BY 4.0, some CC BY-SA, CC BY-NC or CC BY-NC-SA 4.0. Reuse a rule under
-- the terms of its licence and credit its `author` where the licence asks for it; the rule text
-- in `source` is reproduced unaltered, author line included.
--
-- abuse.ch YARAify / YARAhub; the collection is CC0 1.0 per abuse.ch's terms, each rule under its
-- own licence.
ATTACH TABLE datasets.abuse_ch_yara_rules UUID '57335755-576d-5d59-a813-7f2dd68fc813'
(
    rule_name String COMMENT 'The identifier after `rule`',
    file String COMMENT 'File name in the YARAify rule archive; a few files hold several rules',
    rule_index UInt8 COMMENT 'Position of the rule in its file, from 1',
    modifiers Array(LowCardinality(String)) COMMENT 'private and/or global, if given',
    tags Array(String) COMMENT 'Rule tags after the colon, if any',
    imports Array(LowCardinality(String)) COMMENT 'Modules the file imports: pe, elf, math, dotnet, ...',
    author String COMMENT 'meta: author; empty if not given',
    date String COMMENT 'meta: date, as written (usually YYYY-MM-DD)',
    description String COMMENT 'meta: description',
    license LowCardinality(String) COMMENT 'meta: yarahub_license - the licence of this rule',
    yarahub_uuid String COMMENT 'meta: yarahub_uuid',
    reference_md5 String COMMENT 'meta: yarahub_reference_md5, a sample the rule matches',
    reference_link String COMMENT 'meta: yarahub_reference_link',
    matching_tlp LowCardinality(String) COMMENT 'meta: yarahub_rule_matching_tlp',
    sharing_tlp LowCardinality(String) COMMENT 'meta: yarahub_rule_sharing_tlp',
    meta Array(Tuple(key String, value String)) COMMENT 'Every meta entry, in order; keys may repeat',
    source String COMMENT 'The rule''s text, from `rule` (or its modifiers) to its closing brace'
)
ENGINE = MergeTree
ORDER BY (license, rule_name, file, rule_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
