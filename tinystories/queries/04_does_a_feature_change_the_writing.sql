-- Does being told to include dialogue actually change the story? Quotation marks per story,
-- with and without the instruction. The answer is the point: these models follow instructions
-- they were never explicitly trained to follow, at a size where that was not expected.
SELECT has(features, 'Dialogue') AS told_to_use_dialogue,
       count() AS stories,
       round(avg(countMatches(story, '"')), 2) AS avg_quote_marks,
       round(avg(length(story))) AS avg_chars
FROM tinystories
GROUP BY told_to_use_dialogue ORDER BY told_to_use_dialogue;
