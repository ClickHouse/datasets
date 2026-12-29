-- What is loaded, by the agent program that recorded the session.
SELECT
    harness,
    count() AS traces,
    sum(steps) AS messages,
    sum(pictures) AS images,
    formatReadableSize(sum(bytes)) AS size,
    round(countIf(outcome != 'unsure') / traces, 3) AS assessed,
    topKIf(3)(model, model != '') AS top_models
FROM commontraces
GROUP BY harness
ORDER BY traces DESC;
