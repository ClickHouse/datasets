-- The rise of streaming: new shows premiering each year on a broadcast network versus a web
-- channel, and the share that went to streaming.
SELECT
    toYear(premiered) AS year,
    countIf(network_id IS NOT NULL) AS on_networks,
    countIf(web_channel_id IS NOT NULL) AS on_streaming,
    round(on_streaming / (on_networks + on_streaming) * 100, 1) AS streaming_pct
FROM tvmaze_shows
WHERE premiered BETWEEN '1990-01-01' AND today()
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'on_networks, on_streaming';
