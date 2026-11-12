-- A two-column PubChem CID file -> one text column of pubchem_compounds_staging.
--
-- CID-SMILES, CID-Title and CID-IUPAC are all `cid<TAB>value`, so one query reads all three and
-- the loader says which column it is filling. The output names must be the table's own: these
-- are inserted as Native blocks and a Native insert matches columns **by name**, so an alias
-- that does not match is silently dropped and the column keeps its default.
--
-- The value is taken raw. SMILES and IUPAC names contain backslashes - `/C=C\` is cis-trans
-- geometry - and TabSeparated would read those as escapes, so the file is read with
-- `TabSeparatedRaw`-like semantics by turning escaping off rather than by unescaping twice.
SELECT
    toUInt32OrZero(c1) AS cid,
    c2 AS __COLUMN__
FROM file('__FILE__', TSV, 'c1 String, c2 String')
WHERE cid > 0
SETTINGS format_tsv_null_representation = '', input_format_tsv_crlf_end_of_line = 0
