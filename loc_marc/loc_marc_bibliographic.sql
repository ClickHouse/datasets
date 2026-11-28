-- The Library of Congress catalogue as it stood in 2016: about 17 million bibliographic records -
-- books, serials, music, maps, films and recordings, computer files - in MARC 21, the format
-- libraries exchange catalogue records in. This is LC's own cataloguing, national-level, for
-- almost every English-language imprint and materials in hundreds of languages.
--
-- From MDSConnect, the open-access release of LC's MARC Distribution Service: the "unabridged
-- 2016 retrospective" files, which LC makes available at no cost and asks to be attributed. It is
-- a snapshot. LC sells the records catalogued since as a subscription, and nothing newer is open.
--
-- Two layers. The typed columns are what most queries want - title, author, publisher, date,
-- ISBN, call number, subjects - lifted out of the record with the ISBD punctuation trimmed.
-- `fields` is the whole record, every field in order, so anything the columns leave out is still
-- here: `arrayFilter(f -> f.tag = '520', fields)` is the summary, `f.tag = '505'` the contents.
-- Control fields (001-009) are one subfield with an empty code holding the whole value.
--
-- MARC field and subfield meanings: https://www.loc.gov/marc/bibliographic/
ATTACH TABLE datasets.loc_marc_bibliographic UUID '236fd28b-ff37-5423-a2f5-c1d6638f384a'
(
    collection LowCardinality(String) COMMENT 'The MDSConnect file set: BooksAll, Serials, Music, Maps, Visual.Materials, Computer.Files',
    control_number String COMMENT '001, LC''s control number, with its spaces',
    control_number_identifier LowCardinality(String) COMMENT '003, the organisation the control number belongs to: DLC',
    latest_transaction Nullable(DateTime) COMMENT '005, the last change to the record',
    leader String COMMENT 'The 24-character leader',
    record_status LowCardinality(String) COMMENT 'Leader/05: n new, c corrected, d deleted, p increase in encoding level',
    record_type LowCardinality(String) COMMENT 'Leader/06: a language material, c/d music scores, e/f maps, g projected media, i/j sound recordings, m computer file...',
    bibliographic_level LowCardinality(String) COMMENT 'Leader/07: m monograph, s serial, a component part, c collection',
    lccn String COMMENT '010 $a, the Library of Congress Control Number',
    isbn Array(String) COMMENT '020 $a, without hyphens or qualifiers',
    issn Array(String) COMMENT '022 $a',
    oclc Array(String) COMMENT 'OCLC (WorldCat) numbers from 035, without the (OCoLC)ocm prefix',
    title String COMMENT '245 $a $b $n $p',
    responsibility String COMMENT '245 $c, the statement of responsibility as printed',
    author String COMMENT 'The main entry: 100, 110 or 111 with dates',
    edition String COMMENT '250 $a',
    place String COMMENT 'Place of publication, 260 $a or 264 $a',
    publisher String COMMENT '260 $b or 264 $b',
    date_text String COMMENT 'The date as transcribed, 260 $c or 264 $c',
    date_type LowCardinality(String) COMMENT '008/06: s single date, m multiple, r reprint, q questionable, c/d/u serial current/dead/unknown...',
    date1 String COMMENT '008/07-10 as coded; u marks unknown digits (19uu)',
    date2 String COMMENT '008/11-14',
    year Nullable(UInt16) COMMENT 'date1 when it is a complete year',
    country LowCardinality(String) COMMENT '008/15-17, MARC country code: nyu, enk, xxu',
    language LowCardinality(String) COMMENT '008/35-37, MARC language code: eng, ger, fre',
    extent String COMMENT '300 $a: "406 p."',
    lc_call_number String COMMENT '050 $a $b',
    dewey String COMMENT '082 $a',
    subjects Array(String) COMMENT 'Every 6XX heading, subdivisions after " -- "',
    series Array(String) COMMENT '440, 490 and 830',
    fields Array(Tuple(
        tag LowCardinality(String),
        ind1 String,
        ind2 String,
        subfields Array(Tuple(code LowCardinality(String), value String)))) CODEC(ZSTD(3)) COMMENT 'The whole record, every field in order',

    INDEX isbn_idx isbn TYPE bloom_filter GRANULARITY 1,
    INDEX lccn_idx lccn TYPE bloom_filter GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (collection, control_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
