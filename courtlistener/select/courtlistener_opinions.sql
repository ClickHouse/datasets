-- Postgres writes 't'/'f' for a boolean and an empty field for NULL; every column arrives as
-- a String and is converted here.
--
-- There are seven columns in the CSV that could hold the opinion, and which one is filled
-- depends on where CourtListener got the document. They are coalesced into one `text` in
-- order of how close each is to the words the court published, and `text_format` records
-- which won. An eighth column, html_with_citations, is CourtListener's own re-rendering with
-- hyperlinks inserted; it is never loaded, because it duplicates whichever of these is set
-- and doubles the size of the table.
SELECT
    toUInt64OrZero(id) AS id,
    toUInt64OrZero(cluster_id) AS cluster_id,
    type,
    toUInt32OrZero(author_id) AS author_id,
    author_str,
    joined_by_str,
    per_curiam = 't' AS per_curiam,
    toUInt32OrZero(page_count) AS page_count,
    sha1,
    download_url,
    extracted_by_ocr = 't' AS extracted_by_ocr,
    parseDateTimeBestEffortOrZero(date_created) AS date_created,
    parseDateTimeBestEffortOrZero(date_modified) AS date_modified,
    multiIf(plain_text != '', plain_text,
            xml_harvard != '', xml_harvard,
            html_columbia != '', html_columbia,
            html_lawbox != '', html_lawbox,
            html != '', html,
            html_anon_2020 != '', html_anon_2020,
            xml_scan) AS text,
    multiIf(plain_text != '', 'plain',
            xml_harvard != '', 'xml-harvard',
            html_columbia != '', 'html-columbia',
            html_lawbox != '', 'html-lawbox',
            html != '', 'html',
            html_anon_2020 != '', 'html-anon-2020',
            xml_scan != '', 'xml-scan',
            '') AS text_format
FROM table
