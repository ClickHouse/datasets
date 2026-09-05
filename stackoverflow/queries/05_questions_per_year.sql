-- Questions and answers per year: the rise and fall of Stack Overflow.
SELECT toYear(CreationDate) AS year, countIf(PostTypeId = 'Question') AS questions, countIf(PostTypeId = 'Answer') AS answers, round(answers / questions, 2) AS answers_per_question
FROM stackoverflow_posts GROUP BY year ORDER BY year;
