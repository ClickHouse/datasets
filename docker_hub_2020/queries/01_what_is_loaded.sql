-- What is here: Docker Hub repositories by the year they were created, as of May 2020.
--
-- Every public repository Docker Hub listed when Lin, Nadi and Khazaei crawled it, with the number
-- of tags and pulls each had then. A repository created in 2014 and pushed to in 2020 counts in 2014.
SELECT
    toYear(created_at) AS year,
    count() AS repositories,
    countIf(is_automated) AS automated_builds,
    countIf(source_repo_id IS NOT NULL) AS with_git_source,
    sum(tags_count) AS tags,
    sum(pull_count) AS pulls
FROM docker_hub_2020_images
GROUP BY year
ORDER BY year;
