-- Repositories that gained the most stars between the first and the last snapshot of the last 30 days.
SELECT full_name, argMin(stargazers_count, time) AS stars_before, argMax(stargazers_count, time) AS stars_now, stars_now - stars_before AS gained, any(language) AS language
FROM github_repos WHERE time >= now() - INTERVAL 30 DAY GROUP BY full_name HAVING count() >= 2 ORDER BY gained DESC LIMIT 1000;
