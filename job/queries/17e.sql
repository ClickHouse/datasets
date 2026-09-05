-- Join Order Benchmark query 17e
SELECT MIN(n.name) AS member_in_charnamed_movie
FROM job_cast_info AS ci,
     job_company_name AS cn,
     job_keyword AS k,
     job_movie_companies AS mc,
     job_movie_keyword AS mk,
     job_name AS n,
     job_title AS t
WHERE cn.country_code ='[us]'
  AND k.keyword ='character-name-in-title'
  AND n.id = ci.person_id
  AND ci.movie_id = t.id
  AND t.id = mk.movie_id
  AND mk.keyword_id = k.id
  AND t.id = mc.movie_id
  AND mc.company_id = cn.id
  AND ci.movie_id = mc.movie_id
  AND ci.movie_id = mk.movie_id
  AND mc.movie_id = mk.movie_id;
