-- V1 was mostly GPT-3.5 and V2 is GPT-4 alone, and the authors remade the corpus because the
-- first one's vocabulary was too narrow. This counts distinct words in a sample of each, which
-- is the measurement behind that decision.
SELECT 'V1' AS corpus, uniqExact(arrayJoin(splitByNonAlpha(lowerUTF8(story)))) AS distinct_words
FROM (SELECT story FROM tinystories LIMIT 50000)
UNION ALL
SELECT 'V2', uniqExact(arrayJoin(splitByNonAlpha(lowerUTF8(story))))
FROM (SELECT story FROM tinystories_v2 WHERE split = 'train' LIMIT 50000);
