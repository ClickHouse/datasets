-- The words the generator was told to use: typically a verb, a noun and an adjective per story,
-- drawn from a fixed list of words a three- to four-year-old understands. Picking the vocabulary
-- and then asking for a story around it is the whole mechanism by which the corpus stays simple.
SELECT word, count() AS asked_for
FROM tinystories ARRAY JOIN words AS word
GROUP BY word ORDER BY asked_for DESC LIMIT 1000;
