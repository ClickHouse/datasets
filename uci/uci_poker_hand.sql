-- Poker Hand (Cattral and Oppacher, 2007): 1,025,010 five-card hands drawn from a standard deck,
-- each labelled with the poker hand it is.
--
--     SELECT hand, count(), round(count() / sum(count()) OVER (), 6) AS share
--     FROM datasets.uci_poker_hand WHERE file = 'poker-hand-testing.data' GROUP BY hand ORDER BY hand
--
-- The split is unusual and deliberate: the training file is the small one (25,010 hands) and the
-- testing file the big one (1,000,000), and the training file was stratified to over-represent
-- the rare hands. The million test hands are close to the true probabilities - three royal
-- flushes where 1.54 are expected. The files have Windows line endings.
ATTACH TABLE datasets.uci_poker_hand UUID '072c1a34-cd08-503b-b0ce-ad2813c8a993'
(
    file LowCardinality(String) COMMENT 'poker-hand-training-true.data (25,010) or poker-hand-testing.data (1,000,000)',
    row UInt32 COMMENT 'Line number in the file, from 1',
    suits Array(UInt8) COMMENT 'Suit of each of the five cards: 1 hearts, 2 spades, 3 diamonds, 4 clubs',
    ranks Array(UInt8) COMMENT 'Rank of each card: 1 ace, 2 to 10, 11 jack, 12 queen, 13 king',
    hand UInt8 COMMENT '0 nothing, 1 pair, 2 two pairs, 3 three of a kind, 4 straight, 5 flush, 6 full house, 7 four of a kind, 8 straight flush, 9 royal flush'
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
