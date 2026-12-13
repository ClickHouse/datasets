-- Matrix of authors: who tends to remove which other author's lines.
SELECT prev_author || '(a)' AS added_by, author || '(d)' AS deleted_by, count() AS c
FROM clickhouse_line_changes
WHERE sign = -1 AND file_extension IN ('h', 'cpp') AND line_type NOT IN ('Punct', 'Empty') AND author != prev_author AND prev_author != ''
GROUP BY prev_author, author ORDER BY c DESC LIMIT 1 BY prev_author LIMIT 1000;
