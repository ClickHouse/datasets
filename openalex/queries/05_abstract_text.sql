-- Reconstructing an abstract from the inverted index OpenAlex publishes.
--
-- The index maps each word to the positions it occupies: {"Despite":[0],"growing":[1], …}. Sorting
-- the (word, position) pairs by position and joining them with spaces gives the text back. The
-- whitespace is approximate — the index records words, not the characters between them.
SELECT work_id,
       arrayStringConcat(
           arrayMap(x -> x.1,
                    arraySort(x -> x.2,
                              arrayFlatten(arrayMap(
                                  kv -> arrayMap(p -> (kv.1, p), kv.2),
                                  JSONExtractKeysAndValues(inverted_index, 'Array(UInt32)'))))),
           ' ') AS abstract
FROM openalex_abstracts
WHERE work_id = 2741809807;
