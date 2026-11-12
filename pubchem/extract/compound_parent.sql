-- CID-Parent -> the unsalted, uncharged form of each compound.
--
-- A compound that is its own parent is listed pointing at itself; that is stored as 0 rather
-- than repeated, so `parent_cid != 0` means "this is a salt, a charged species or a hydrate of
-- something else".
SELECT
    toUInt32OrZero(c1) AS cid,
    if(toUInt32OrZero(c2) = toUInt32OrZero(c1), 0, toUInt32OrZero(c2)) AS parent_cid
FROM file('__FILE__', TSV, 'c1 String, c2 String')
WHERE cid > 0
