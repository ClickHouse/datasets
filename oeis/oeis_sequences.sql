-- One row per OEIS sequence: its name, where its index starts, and how many terms are published.
--
--     -- The sequences everyone cites: the 'core' keyword, oldest first.
--     SELECT concat('A', leftPad(toString(s.a_number), 6, '0')) AS id, s.name, s.terms
--     FROM datasets.oeis_sequences s
--     INNER JOIN datasets.oeis_keywords k ON k.a_number = s.a_number
--     WHERE k.keyword = 'core' ORDER BY s.a_number
--
-- THE NAME IS THE SEQUENCE'S DEFINITION, and it is prose rather than notation: "The prime
-- numbers.", "Number of groups of order n.", "a(n) = n*(n+1)/2.". Searching it is how most
-- people find things when they do not have the terms to hand.
ATTACH TABLE datasets.oeis_sequences UUID 'ab6ea6f6-1724-594c-ad81-b94c79b3c606'
(
    a_number UInt32,
    name String,                                -- the %N line: the sequence's definition
    -- The first number on the %O line: the index of the first term, which is the n of the first
    -- row in `oeis`. 1 for most sequences, 0 for many, and occasionally negative.
    offset_first Int32,
    -- The second number on the %O line, which is an OEIS convention rather than a mathematical
    -- one: the position (1-based, counting from the first term) of the first entry greater than
    -- 1 in absolute value. It exists to help the search engine rank matches and is kept because
    -- dropping a published field is not this collection's habit.
    offset_second Int32,
    terms UInt32,                               -- how many terms the published entry carries
    author String                               -- the %A line, as published
)
ENGINE = MergeTree
PARTITION BY tuple()
ORDER BY a_number
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
