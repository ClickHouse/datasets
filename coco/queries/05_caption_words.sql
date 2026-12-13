-- The most common content words in 616,767 captions. The function words go first, and what is
-- left says what COCO's photographers pointed their cameras at.
SELECT word, count() AS uses
FROM coco_captions
ARRAY JOIN splitByRegexp('[^a-z]+', lower(caption)) AS word
WHERE length(word) > 2
  AND word NOT IN ('the', 'and', 'with', 'are', 'that', 'has', 'his', 'her', 'its', 'for', 'from',
                   'some', 'next', 'top', 'there', 'other', 'two', 'while', 'near', 'side', 'front', 'down', 'them')
GROUP BY word
ORDER BY uses DESC
LIMIT 1000;
