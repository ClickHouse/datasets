-- The insurers' tables of contents: which plan is priced by which file, every month, in full.
--
-- Since July 2022 every US health insurer and self-insured group plan has had to publish,
-- monthly, machine-readable files of the rates it has negotiated with every provider in its
-- networks (the in-network rates files) and of what it has actually paid out-of-network (the
-- allowed amounts files) - the Transparency in Coverage rule, 45 CFR 147.212. Because one file
-- usually serves thousands of employer plans, insurers publish "tables of contents": JSON
-- documents that list reporting structures, each a set of plans and the files that price them.
--
-- One row per file per reporting structure per index document: a structure that names three
-- in-network files and an allowed amounts file is four rows. The structure's plans are in
-- payer_prices_plans, joined on (source, edition, index_id, structure) - kept apart because a
-- structure can list hundreds of files and over a hundred plans, and writing every plan on every
-- file row would be the product: about 250 million rows for Anthem's index instead of 45 million
-- and 0.7 million. Aetna publishes the same information in a format of its own (a file list with
-- the plans on each file), and each of its files is one structure here.
--
-- A full snapshot per source and edition - the insurer's month, as it dates its files - is kept,
-- not just changes: plans move between files, files are renamed, and Anthem keeps only the
-- current month online, so what is not captured that month is gone.
--
-- file_url is the location as published, except that a signed link is left empty: Anthem's and Cigna's links are
-- signed CloudFront URLs, Anthem's expire after about a month. file_key is the same URL without its
-- query string, which is what identifies a file; the same file_name on several of Anthem's state
-- hosts is one object.
ATTACH TABLE datasets.payer_prices_toc UUID 'd018844f-ff34-55d7-a6dc-1b917bc45035'
(
    source LowCardinality(String) COMMENT 'Where it was collected: uhc, anthem, aetna_alicsi, cigna, hcsc_illinois, centene, ...',
    edition Date COMMENT 'The insurer''s month: the date it puts on the index (2026-11-01, Aetna 2026-11-05, HCSC 2026-11-20)',
    index_id UInt64 COMMENT 'The index document this row is from: payer_prices_indexes.index_id',
    structure UInt32 COMMENT '1-based position of the reporting structure in the index; payer_prices_plans.structure',
    file_type LowCardinality(String) COMMENT 'in_network or allowed_amount',
    description String COMMENT 'The file''s description in the index, if any',
    file_url String COMMENT 'location as published; empty when the link is signed (Anthem, Cigna) - its signature expires and is in the raw archive',
    file_key String COMMENT 'location without its query string: the file''s identity',
    file_name String COMMENT 'The last path segment of file_key'
)
ENGINE = MergeTree
ORDER BY (source, edition, file_key, index_id, structure)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
