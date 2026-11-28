-- Every volume in the HathiTrust Digital Library: about 19 million books, serial volumes and
-- documents scanned from the collections of research libraries - most of them by Google - with
-- the volume's bibliographic summary and, the reason this file exists, its copyright
-- determination: whether the scan is open to read (public domain, Creative Commons) or closed
-- (in copyright), and why.
--
-- From the monthly full Hathifile. A row is a volume (`htid`); a multi-volume work or a run of a
-- journal is many rows sharing `ht_bib_key`, told apart by `description` ('v.5', 'no. 1-10
-- 1936'). The full text is not here, only whether it can be read and where:
-- https://babel.hathitrust.org/cgi/pt?id=<htid>.
--
-- Bibliographic fields are as the contributing library catalogued them - HathiTrust does not
-- edit them - so `imprint` and `title` are MARC transcriptions with their punctuation.
--
-- Field definitions: https://www.hathitrust.org/member-libraries/resources-for-librarians/data-resources/hathifiles/hathifiles-description/
-- Rights and reason codes: https://www.hathitrust.org/the-collection/preservation/rights-database/
ATTACH TABLE datasets.hathitrust_volumes UUID '88d2a840-0cc5-552c-a50d-1c616f7e2c7c'
(
    htid String COMMENT 'The volume: <namespace>.<id>, e.g. mdp.39015018415946 (mdp is Michigan)',
    access LowCardinality(String) COMMENT 'allow or deny: whether the full text can be read in the US',
    rights LowCardinality(String) COMMENT 'pd, pdus, ic, ic-world, und, op, cc-by-4.0, cc-zero, ...',
    ht_bib_key UInt64 COMMENT 'HathiTrust''s catalogue record; volumes of one work share it',
    description String COMMENT 'Which volume of the record: v.5, 1936, no. 1-10',
    source LowCardinality(String) COMMENT 'The contributing library''s code: MIU, NYP, CHI...',
    source_bib_num String COMMENT 'The record''s id in that library''s catalogue',
    oclc_num Array(String) COMMENT 'WorldCat numbers',
    isbn Array(String),
    issn Array(String),
    lccn Array(String),
    title String,
    imprint String COMMENT 'Place, publisher and date as transcribed',
    rights_reason_code LowCardinality(String) COMMENT 'Why the rights are what they are: bib (from the catalogue record), crms (copyright review), ren (renewal research), gfv (Google full view)...',
    rights_timestamp DateTime COMMENT 'When the rights determination was last made',
    us_gov_doc_flag Bool COMMENT 'A US federal government document',
    rights_date_used UInt16 COMMENT 'The date the rights determination was based on; 9999 when there was none',
    pub_place LowCardinality(String) COMMENT 'MARC country code from 008: nyu, enk, xx',
    lang LowCardinality(String) COMMENT 'MARC language code from 008',
    bib_fmt LowCardinality(String) COMMENT 'BK book, SE serial, MP map, MU music, CF computer file, VM visual, MX mixed',
    collection_code LowCardinality(String),
    content_provider_code LowCardinality(String) COMMENT 'The institution that contributed the volume',
    responsible_entity_code LowCardinality(String) COMMENT 'The institution responsible for it',
    digitization_agent_code LowCardinality(String) COMMENT 'Who scanned it: google, ia, the library itself...',
    access_profile_code LowCardinality(String) COMMENT 'open, google (download restrictions on Google scans) or page (page at a time)',
    author String
)
ENGINE = MergeTree
ORDER BY htid
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
