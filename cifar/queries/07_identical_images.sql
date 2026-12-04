-- Images that appear twice in CIFAR-100, byte for byte - and are labelled differently.
--
-- Hashing the 3,072 pixel bytes finds exact copies without decoding anything. CIFAR-10 has
-- none. CIFAR-100 has 26 pairs: 10 of them have one copy in train and the other in test, so a
-- model can be tested on an image it was trained on, and 17 carry two different fine labels.
-- The disagreements are the pairs a person would also hesitate over - eight seal/otter, four
-- baby/girl, two snake/worm, and one each of willow/oak, mouse/shrew, spider/crab and
-- whale/shark - so the same picture is scored right under one label and wrong under the other.
-- The nine pairs that agree are all aquarium_fish. (Audits such as ciFAIR count far more
-- near-duplicates between the splits; these are only the exact ones.)
--
-- The same query on svhn finds two pairs, both of neighbouring ids: extra 32324/32325, both
-- labelled 1, and train 25235/25236, labelled 9 and 4 - one crop stored twice with two answers.
SELECT groupArray((split, id)) AS copies,
       groupArray(label_name) AS labels,
       uniqExact(label) > 1 AS labels_disagree
FROM cifar100
GROUP BY cityHash64(pixels)
HAVING count() > 1
ORDER BY labels_disagree DESC, copies;
