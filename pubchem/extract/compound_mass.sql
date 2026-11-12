-- CID-Mass -> the formula and the two masses.
--
-- Four columns: cid, molecular formula in Hill order, monoisotopic mass, exact mass. The two
-- masses agree to eight decimal places for almost everything - they differ only where the most
-- abundant isotopologue is not the one built from each element's most abundant isotope - and
-- neither is the average molecular weight, which this file does not carry.
SELECT
    toUInt32OrZero(c1) AS cid,
    c2 AS formula,
    toFloat64OrZero(c3) AS monoisotopic_mass,
    toFloat64OrZero(c4) AS exact_mass
FROM file('__FILE__', TSV, 'c1 String, c2 String, c3 String, c4 String')
WHERE cid > 0
