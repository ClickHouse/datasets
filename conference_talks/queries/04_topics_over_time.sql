-- The share of talks that mention a topic, by year.
SELECT toYear(date) AS year, uniqExact(talk_id) AS talks,
       round(100 * uniqExactIf(talk_id, hasToken(lower(text), 'rust')) / talks, 1) AS rust,
       round(100 * uniqExactIf(talk_id, hasToken(lower(text), 'docker')) / talks, 1) AS docker,
       round(100 * uniqExactIf(talk_id, hasToken(lower(text), 'blockchain')) / talks, 1) AS blockchain,
       round(100 * uniqExactIf(talk_id, hasToken(lower(text), 'llm') OR hasToken(lower(text), 'llms')) / talks, 1) AS llm
FROM conference_talks_speech
INNER JOIN conference_talks USING (talk_id)
GROUP BY year
ORDER BY year;
