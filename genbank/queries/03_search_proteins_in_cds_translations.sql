-- Searching proteins inside nucleotide records: every CDS in the phage division whose translation
-- contains the HNH endonuclease motif - a regular expression over 'translation' qualifiers.
SELECT
    organism,
    accession,
    arrayFirst(q -> q.name = 'product', f.qualifiers).value AS product,
    length(arrayFirst(q -> q.name = 'translation', f.qualifiers).value) AS protein_length
FROM datasets.genbank_records
ARRAY JOIN features AS f
WHERE division = 'PHG' AND f.key = 'CDS'
  AND match(arrayFirst(q -> q.name = 'translation', f.qualifiers).value, 'H.{2,4}N.{8,14}H.{3}C')
LIMIT 1000;
