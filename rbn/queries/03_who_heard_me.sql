-- Who heard one station during one contest, and how well. The sort key is (band, tx_call, time),
-- so this is a range scan; finding it by *receiver* instead uses the bloom filter on rx_call.
SELECT rx_call, any(rx_continent) AS continent, count() AS spots,
       round(avg(snr_db), 1) AS avg_snr, max(snr_db) AS best_snr
FROM rbn_spots
WHERE band = '20m' AND tx_call = 'Z32TO'
  AND time >= '2023-11-25' AND time < '2023-11-27'
GROUP BY rx_call
ORDER BY spots DESC
LIMIT 25;
