-- What is loaded: both tables, their splits and their classes.
--
-- 50,000 training and 10,000 test images in each. CIFAR-10 has ten classes of 6,000 and
-- CIFAR-100 a hundred of 600, both split 5:1 between train and test exactly.
SELECT * FROM (
    SELECT 'cifar10' AS tbl, split, count() AS images, uniqExact(label) AS classes,
           min(c) AS smallest_class, max(c) AS largest_class
    FROM (SELECT split, label, count() OVER (PARTITION BY split, label) AS c FROM cifar10)
    GROUP BY split
    UNION ALL
    SELECT 'cifar100', split, count(), uniqExact(label), min(c), max(c)
    FROM (SELECT split, label, count() OVER (PARTITION BY split, label) AS c FROM cifar100)
    GROUP BY split
)
ORDER BY tbl, split DESC;
