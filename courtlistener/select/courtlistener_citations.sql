SELECT
    toUInt64OrZero(id) AS id,
    toUInt64OrZero(cluster_id) AS cluster_id,
    toUInt32OrZero(volume) AS volume,
    reporter,
    page,
    toUInt8OrZero(type) AS type
FROM table
