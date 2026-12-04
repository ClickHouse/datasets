-- A nearest-neighbour classifier in one query: each test image gets the label of the closest
-- of the 60,000 training images, by Euclidean distance over the raw pixels.
--
-- This is the baseline in LeCun's MNIST table, and the whole training set is the model. 200 test
-- images against all 60,000 training images is twelve million 784-dimensional distances, about
-- ten seconds and gets 4.5% wrong. Drop the id filter and all 10,000 take about seven minutes on
-- 16 threads and get 3.09% wrong - the figure in LeCun's table for Euclidean k-NN, to the digit.
--
-- Mind which 200. MNIST's test set is not shuffled: ids 0-4,999 were written by high-school
-- students and 5,000-9,999 by Census Bureau staff, and this classifier gets 4.42% of the first
-- half wrong against 1.76% of the second. A prefix of the test set overstates the error; sampling
-- by id % 50 spreads the 200 across both halves.
WITH
    train AS (SELECT label, arrayMap(x -> toFloat32(x), reinterpret(pixels, 'Array(UInt8)')) AS v
              FROM mnist WHERE split = 'train'),
    test AS (SELECT id, label, arrayMap(x -> toFloat32(x), reinterpret(pixels, 'Array(UInt8)')) AS v
             FROM mnist WHERE split = 'test' AND id % 50 = 0)
SELECT count() AS tested,
       countIf(predicted = actual) AS right,
       round(100 * (1 - right / tested), 1) AS error_percent
FROM (
    SELECT test.id, any(test.label) AS actual,
           argMin(train.label, L2SquaredDistance(test.v, train.v)) AS predicted
    FROM test CROSS JOIN train
    GROUP BY test.id
);
