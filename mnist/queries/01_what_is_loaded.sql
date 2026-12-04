-- What is loaded: eight tables, 3.4 million images, and the classes each one has.
SELECT * FROM (
    SELECT 'mnist' AS t, count() AS images, uniqExact(label) AS classes, countIf(split = 'train') AS train, countIf(split = 'test') AS test FROM mnist
    UNION ALL SELECT 'qmnist', count(), uniqExact(label), countIf(split = 'train'), countIf(split = 'test') FROM qmnist
    UNION ALL SELECT 'xnist', count(), uniqExact(label), 0, 0 FROM xnist
    UNION ALL SELECT 'fashion_mnist', count(), uniqExact(label), countIf(split = 'train'), countIf(split = 'test') FROM fashion_mnist
    UNION ALL SELECT 'kmnist', count(), uniqExact(label), countIf(split = 'train'), countIf(split = 'test') FROM kmnist
    UNION ALL SELECT 'kuzushiji49', count(), uniqExact(label), countIf(split = 'train'), countIf(split = 'test') FROM kuzushiji49
    UNION ALL SELECT 'kuzushiji_kanji', count(), uniqExact(codepoint), 0, 0 FROM kuzushiji_kanji
    UNION ALL SELECT 'emnist (byclass)', count(), uniqExact(label), countIf(split = 'train'), countIf(split = 'test') FROM emnist WHERE split_name = 'byclass'
)
ORDER BY images DESC;
