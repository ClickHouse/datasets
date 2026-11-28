-- Every document FARA registrants have filed that the Justice Department publishes: registration
-- statements, supplemental statements (the six-monthly reports of activities and money),
-- amendments, Exhibits A/B (who the principal is and what the agreement says), C and D, short
-- forms, and informational materials - the propaganda, press releases and lobbying letters an
-- agent distributes, which the act requires them to file. One row per document, with the URL of
-- its PDF on efile.fara.gov.
--
--     SELECT document_type, count() FROM datasets.fara_registrant_docs
--     WHERE foreign_principal_country = 'QATAR' GROUP BY document_type ORDER BY 2 DESC
--
-- The documents themselves are PDFs, most of them scans, and are not loaded: this is the index.
-- About 28,000 documents stamped before 2008 have no PDF online; their `url` is the literal
-- 'Available-FARA-Public-Office', meaning paper in the FARA Unit's public reading room.
-- `date_stamped` is the date the FARA Unit stamped the document received; a handful of rows carry
-- an impossible year (0200 for 2001) and are kept as filed.
--
-- US Department of Justice, FARA Unit (efile.fara.gov bulk data), public domain.
ATTACH TABLE datasets.fara_registrant_docs UUID 'cd1ddbd4-2306-546d-94a2-b3d537c2f4e2'
(
    registration_number UInt32 COMMENT 'Joins fara_registrants',
    date_stamped Nullable(Date32) COMMENT 'When the FARA Unit stamped the document received',
    document_type LowCardinality(String) COMMENT 'Registration Statement, Supplemental Statement, Amendment, Exhibit AB, Exhibit C, Exhibit D, Short-Form, Informational Materials, Dissemination Report, Conflict Provision',
    registrant_name String,
    short_form_name String COMMENT 'For a short form, the person who filed it',
    foreign_principal_name String,
    foreign_principal_country LowCardinality(String),
    url String COMMENT 'The PDF on efile.fara.gov, or ''Available-FARA-Public-Office'' for paper-only documents'
)
ENGINE = MergeTree
ORDER BY (registration_number, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
