-- CID-Date -> when the CID first appeared in PubChem.
SELECT
    toUInt32OrZero(c1) AS cid,
    toDateOrDefault(c2, toDate('1970-01-01')) AS created
FROM file('__FILE__', TSV, 'c1 String, c2 String')
WHERE cid > 0
