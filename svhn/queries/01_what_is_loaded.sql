-- What is loaded: the three splits and their sizes.
--
-- 73,257 train, 26,032 test and 531,131 extra, as the dataset page states. "extra" is the
-- larger and easier set the authors offer as additional training data, which is how nearly
-- every published result uses it.
SELECT split, count() AS images, uniqExact(label) AS labels, formatReadableSize(sum(length(pixels))) AS pixels
FROM svhn
GROUP BY split
ORDER BY images DESC;
