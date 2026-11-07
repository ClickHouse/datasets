-- What the First Congress did, in the order it did it.
--
-- Chapter I, 1 Stat. 23, signed on 1 June 1789: "An Act to regulate the Time and Manner of
-- administering certain Oaths". Before Congress could tax anything or create anything it had
-- to decide how its own members would swear to the Constitution, and that is the first law
-- the United States ever passed.
--
-- Then revenue — duties on imports, then duties on tonnage — and then, on 27 July, the first
-- executive department, which was Foreign Affairs. War followed on 7 August and the Treasury
-- on 2 September. Chapter V, the Collection Act, is 83,000 characters: the machinery for
-- actually gathering the duties enacted three weeks earlier, and by a distance the longest
-- thing the First Congress wrote.
--
-- Volume 1 covers 1789 to 1799 and is numbered in Roman numerals, because that is how the
-- Statutes at Large prints it.
SELECT citation,
       stat_citation,
       approved_date,
       title,
       length(text) AS chars
FROM govinfo_statutes
WHERE volume = 1 AND approved_date < '1790-01-01'
ORDER BY page
LIMIT 30;
