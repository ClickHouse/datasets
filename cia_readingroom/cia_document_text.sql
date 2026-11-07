-- The OCR of each declassified document.
--
-- Scanned typescript from the 1940s to the 1990s, much of it carbon copy, much of it stamped
-- and redacted. The OCR is correspondingly rough; see the dataset README. Joined to
-- cia_documents on `doc_id`.
ATTACH TABLE datasets.cia_document_text UUID '97f53369-a9b3-595d-8d5d-6a070b82cc71'
(
    doc_id String,
    chars UInt32 COMMENT 'Length of the OCR, which is the quickest way to find the documents that are a single redacted page',
    text String CODEC(ZSTD(9))
)
ENGINE = MergeTree
ORDER BY doc_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
