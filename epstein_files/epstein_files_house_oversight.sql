-- The House Oversight Committee's Epstein estate documents: 25,800 files of the November 2025 release, as text.
--
-- On 12 November 2025 the House Committee on Oversight and Government Reform released documents it
-- had subpoenaed from the estate of Jeffrey Epstein - emails, correspondence, articles, book
-- drafts, photographs of pages - stamped HOUSE_OVERSIGHT_010477 to HOUSE_OVERSIGHT_033600, as a
-- Google Drive of images and text files. This is the text of that release, one row per file: the
-- Committee's own text files (TEXT/) as extracted, and the images (IMAGES/) through Tesseract OCR.
-- It is a different body of material from `epstein_files`, which is the DOJ/FBI production
-- (EFTA stamps): the two share no Bates number.
--
--     SELECT bates_number, source, substring(text, 1, 200)
--     FROM datasets.epstein_files_house_oversight
--     WHERE hasAllTokens(text, 'flight manifest')
--     ORDER BY bates_number
--
-- 2,867 documents are here TWICE, once from each folder: the Committee released a text file and an
-- image of the same stamped page. The TEXT version is the Committee's extraction and is the cleaner
-- one ('jeevacation@gmail.com' where the OCR of the image reads 'jeeyacation'); pick one per
-- document with `ORDER BY source = 'TEXT' DESC LIMIT 1 BY bates_number`.
--
-- LICENCE. None is granted. The text comes from tensonaut/EPSTEIN_FILES_20K on Hugging Face, since
-- withdrawn, here as re-uploaded verbatim to teyler/epstein-files-20k (revision pinned; identical,
-- by content hash, to the copy on the ClickHouse Cloud service in AI_CH_*). Its card states that it
-- grants no licence and that the underlying documents remain the copyright of their authors; the
-- release itself is a public record of a congressional committee. Redactions are the Committee's.
ATTACH TABLE datasets.epstein_files_house_oversight UUID '576ec49f-4a6c-50a6-8139-97f9ed34ab03'
(
    bates_number String,                        -- 'HOUSE_OVERSIGHT_020367', the Committee's stamp. The citation.
    source LowCardinality(String),              -- 'TEXT': the Committee's text file; 'IMAGES': OCR of an image
    volume UInt8,                               -- the numbered folder of the release, IMAGES-001..012, TEXT-001..002
    filename String,                            -- as in the release: 'IMAGES-005-HOUSE_OVERSIGHT_020367.txt'
    text String,                                -- verbatim (TEXT files start with a UTF-8 BOM); 7 are empty, 462 under 50 characters

    -- Full-text search over `text`, case-insensitively: `hasToken(text, 'Word')`, `hasAllTokens`,
    -- `hasAnyTokens`. LIKE and position() do not use it. This is OCR for most rows: absence of a
    -- word is not evidence it is absent from the documents.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
-- By stamp, so a document's two versions sit together.
ORDER BY (bates_number, source)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
