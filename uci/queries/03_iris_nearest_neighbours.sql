-- k-nearest-neighbour classification of the iris flowers, in SQL, scored leave-one-out.
--
-- Each flower is classified by a vote of the k flowers nearest to it in the four measurements,
-- itself excluded. 150 x 149 distances is nothing, so this is a plain cross join; the vote is
-- topK(1) over the k nearest classes. About 96% of flowers come out right whatever k is - the
-- handful that do not are versicolor and virginica, which overlap, while setosa is separable by
-- petal length alone.
WITH flowers AS
(
    SELECT row, [sepal_length, sepal_width, petal_length, petal_width] AS v, class
    FROM uci_iris
    WHERE file = 'bezdekIris.data'
)
SELECT k,
       round(avg(predicted = class), 4) AS accuracy,
       countIf(predicted != class) AS misclassified
FROM
(
    SELECT k, a.row, any(a.class) AS class,
           arrayReduce('topK(1)', arraySlice(arrayMap(x -> x.2,
               arraySort(x -> x.1, groupArray((L2Distance(a.v, b.v), b.class)))), 1, k))[1] AS predicted
    FROM flowers AS a
    CROSS JOIN flowers AS b
    CROSS JOIN (SELECT arrayJoin([1, 3, 5, 15]) AS k) AS ks
    WHERE a.row != b.row
    GROUP BY k, a.row
)
GROUP BY k
ORDER BY k;
