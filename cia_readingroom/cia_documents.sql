-- The index of the CIA's FOIA reading room: a million declassified documents, with the date
-- each was written and the date it was let out.
--
-- Mirrored to the Internet Archive as the `ciareadingroom` collection, which is where this
-- reads it from. Works of the US government; public domain.
--
-- This is the catalogue. The OCR of the documents themselves is in cia_document_text, which
-- is a separate and much slower backfill - a million files fetched one at a time.
ATTACH TABLE datasets.cia_documents UUID 'de2a0343-76cd-567e-b5bf-ecf784e19a9a'
(
    doc_id String COMMENT 'The CIA document number, which is also the file name: 0000007171',
    identifier String COMMENT 'The Internet Archive item: archive.org/details/<identifier>',
    title String COMMENT 'The document title as the CIA catalogued it, usually in capitals because that is how the cover sheet was typed',
    doc_date Date32 COMMENT 'When the document was written. 1900-01-01 where the CIA recorded none, which is common',
    released_at DateTime COMMENT 'When the Internet Archive published the scan, which is a proxy for the declassification release',
    item_size UInt64 COMMENT 'Bytes of the whole Archive item: the PDF, the page images and the OCR together'
)
ENGINE = MergeTree
ORDER BY (doc_date, doc_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
