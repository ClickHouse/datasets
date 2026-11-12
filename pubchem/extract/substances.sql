-- SID-Map -> pubchem_substances.
--
-- Three or four columns: sid, the depositing source, that depositor's own registry identifier,
-- and the CID PubChem matched it to - which is absent for a mixture, a polymer or a structure
-- it could not parse. `input_format_tsv_allow_variable_number_of_columns` is what lets the
-- three-column rows through; without it the file fails on the first unmatched substance.
-- TabSeparatedRaw, not TabSeparated. These files are not escaped: a chemical name can end in
-- a backslash - 'Magnesium aspirin\\' is CID 8591's - and TabSeparated reads a backslash before
-- a newline as an escaped newline, swallowing the row boundary and failing with "Tab found
-- where line feed is expected" 550,404 rows into the synonyms. Raw splits on tabs and newlines
-- and interprets nothing, which is what a file nobody escaped needs.
SELECT
    toUInt32OrZero(c1) AS sid,
    c2 AS source,
    c3 AS registry_id,
    toUInt32OrZero(c4) AS cid
FROM file('__FILE__', TabSeparatedRaw, 'c1 String, c2 String, c3 String, c4 String')
WHERE sid > 0
SETTINGS input_format_tsv_allow_variable_number_of_columns = 1
