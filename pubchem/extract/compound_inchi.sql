-- CID-InChI-Key -> the InChI and its hash.
--
-- Three columns: cid, the standard InChI, and the InChIKey. The InChI contains slashes and
-- layer separators but no tabs, so it survives a tab split intact.
-- TabSeparatedRaw, not TabSeparated. These files are not escaped: a chemical name can end in
-- a backslash - 'Magnesium aspirin\\' is CID 8591's - and TabSeparated reads a backslash before
-- a newline as an escaped newline, swallowing the row boundary and failing with "Tab found
-- where line feed is expected" 550,404 rows into the synonyms. Raw splits on tabs and newlines
-- and interprets nothing, which is what a file nobody escaped needs.
SELECT
    toUInt32OrZero(c1) AS cid,
    c2 AS inchi,
    c3 AS inchikey
FROM file('__FILE__', TabSeparatedRaw, 'c1 String, c2 String, c3 String')
WHERE cid > 0
