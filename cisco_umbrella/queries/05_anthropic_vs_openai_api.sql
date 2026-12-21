-- Trends in the usage of the Anthropic and OpenAI APIs, week by week.
-- This is trend analysis, not a comparison: the shape of each line means more than the distance between them.
-- The inverse of the rank, times 1e9 for convenience, approximates the usage: popularity follows Zipf's law.
-- These are the API hosts alone. Claude Code calls api.anthropic.com, while ChatGPT and its apps mostly use chatgpt.com.
SELECT toStartOfWeek(date, 1) AS week, domain, round(avg(1e9 / rank)) AS usage
FROM cisco_umbrella
WHERE domain IN ('api.anthropic.com', 'api.openai.com') AND rank > 0
GROUP BY week, domain
ORDER BY week, domain
FORMAT Chart
SETTINGS chart_x = 'week', chart_y = 'usage', chart_series = 'domain';
