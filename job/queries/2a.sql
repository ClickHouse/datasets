-- Join Order Benchmark query 2a
SELECT MIN(t.title) AS movie_title
FROM job_company_name AS cn,
     job_keyword AS k,
     job_movie_companies AS mc,
     job_movie_keyword AS mk,
     job_title AS t
WHERE cn.country_code ='[de]'
  AND k.keyword ='character-name-in-title'
  AND cn.id = mc.company_id
  AND mc.movie_id = t.id
  AND t.id = mk.movie_id
  AND mk.keyword_id = k.id
  AND mc.movie_id = mk.movie_id;
