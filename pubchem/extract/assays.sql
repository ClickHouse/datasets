-- bioassays.tsv -> pubchem_assays. Twenty-one columns and a header line.
--
-- The six identifier columns are semicolon-separated lists in the source, and empty far more
-- often than not: most assays are measured against a cell line or a whole organism rather than
-- a named protein. `splitByChar` on an empty string gives [''], so each is filtered rather than
-- split blindly - an array of one empty string is worse than an empty array, because `length()`
-- then says the assay has a target.
--
-- The dates are YYYYMMDD with no separators, which `parseDateTimeBestEffort` reads as a date
-- and `toDate` on the raw string does not.
-- TabSeparatedRaw, not TabSeparated. These files are not escaped: a chemical name can end in
-- a backslash - 'Magnesium aspirin\\' is CID 8591's - and TabSeparated reads a backslash before
-- a newline as an escaped newline, swallowing the row boundary and failing with "Tab found
-- where line feed is expected" 550,404 rows into the synonyms. Raw splits on tabs and newlines
-- and interprets nothing, which is what a file nobody escaped needs.
SELECT
    toUInt32OrZero(c1) AS aid,
    c2 AS name,
    toDate(parseDateTimeBestEffortOrZero(c3)) AS deposited,
    toDate(parseDateTimeBestEffortOrZero(c4)) AS modified,
    c5 AS source_name,
    c6 AS source_id,
    c7 AS substance_type,
    c8 AS outcome_type,
    c9 AS project_category,
    c10 AS assay_group,
    c11 AS assay_types,
    arrayFilter(x -> x != '', splitByChar(';', c12)) AS target_accessions,
    arrayFilter(x -> x != '', splitByChar(';', c13)) AS uniprot_ids,
    arrayFilter(x -> x != 0, arrayMap(x -> toUInt32OrZero(x), splitByChar(';', c14))) AS gene_ids,
    arrayFilter(x -> x != 0, arrayMap(x -> toUInt32OrZero(x), splitByChar(';', c15))) AS target_taxids,
    arrayFilter(x -> x != 0, arrayMap(x -> toUInt32OrZero(x), splitByChar(';', c16))) AS taxonomy_ids,
    arrayFilter(x -> x != 0, arrayMap(x -> toUInt32OrZero(x), splitByChar(';', c17))) AS cell_ids,
    toUInt32OrZero(c18) AS tested_sids,
    toUInt32OrZero(c19) AS active_sids,
    toUInt32OrZero(c20) AS tested_cids,
    toUInt32OrZero(c21) AS active_cids
FROM file('__FILE__', TabSeparatedRaw,
     'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String,
      c9 String, c10 String, c11 String, c12 String, c13 String, c14 String, c15 String,
      c16 String, c17 String, c18 String, c19 String, c20 String, c21 String')
WHERE aid > 0
SETTINGS input_format_tsv_skip_first_lines = 1,
         input_format_tsv_allow_variable_number_of_columns = 1
