-- The reference lists of the works above, one row per citation, in the order the publisher deposited
-- them. `ref_doi` is filled only where the publisher identified the cited work by DOI, which is what
-- makes this a citation graph; the rest is free text and is all a reader gets for older references.
ATTACH TABLE datasets.crossref_references UUID '2dc036e1-5907-5e21-816f-ec0998c93683'
(
    doi String,                                 -- the citing work
    sequence UInt16,                            -- position in its reference list, from 1
    ref_doi String,                             -- the cited work, '' when not deposited as a DOI
    key String,                                 -- the publisher's own label for this reference
    unstructured String,                        -- the whole citation as one string
    article_title String,
    journal_title String,
    volume String,
    first_page String,
    year UInt16,
    author String
)
ENGINE = ReplacingMergeTree
ORDER BY (doi, sequence)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
