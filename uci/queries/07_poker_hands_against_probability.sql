-- The million poker test hands against probability theory.
--
-- The test file is a uniform sample of five-card hands, so its counts should match the number
-- of ways to deal each hand from a 52-card deck out of C(52, 5) = 2,598,960 - and they do, down
-- to three royal flushes where 1.54 are expected. The training file is the opposite: 25,010
-- hands stratified so the rare ones occur at all, which is why a model trained on it and scored
-- on this overrates its own skill at the hands that matter least.
SELECT hand,
       ['nothing', 'one pair', 'two pairs', 'three of a kind', 'straight', 'flush', 'full house',
        'four of a kind', 'straight flush', 'royal flush'][hand + 1] AS name,
       count() AS observed,
       round(1000000 * [1302540, 1098240, 123552, 54912, 10200, 5108, 3744, 624, 36, 4][hand + 1] / 2598960, 2) AS expected
FROM uci_poker_hand
WHERE file = 'poker-hand-testing.data'
GROUP BY hand
ORDER BY hand;
