-- Languages of the repositories that were starred yesterday, weighted by stars gained.
SELECT language, count() AS repos, sum(stargazers_count) AS total_stars FROM github_repos WHERE time >= today() - 1 GROUP BY language ORDER BY repos DESC LIMIT 1000;
