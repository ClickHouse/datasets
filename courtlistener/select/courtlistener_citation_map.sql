SELECT
    toUInt64OrZero(id) AS id,
    toUInt64OrZero(citing_opinion_id) AS citing_opinion_id,
    toUInt64OrZero(cited_opinion_id) AS cited_opinion_id,
    toUInt32OrZero(depth) AS depth
FROM table
