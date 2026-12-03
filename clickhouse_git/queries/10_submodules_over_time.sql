-- Submodules over time. The number of git submodules at the end of every month, with the ones added
-- and removed in it.
--
-- Submodules are read from the `[submodule "..."]` lines of `.gitmodules`. A plain running sum of
-- those lines drifts badly - it ends at 173 rather than 146 - because the file is edited in a
-- branch, again in its revert, and again in the revert of the revert. So each submodule is followed
-- by name, and its most recent change in a month decides whether it is present.
--
-- One submodule was added and another removed only by a merge commit, which git-import does not
-- record, so the count can be off by one or two from the tree.
WITH
    per_name AS
    (
        SELECT extract(line, '^\\[submodule "(.+)"\\]$') AS name, toStartOfMonth(time) AS month,
               argMax(sign, (time, sign)) = 1 AS present
        FROM clickhouse_line_changes
        WHERE path = '.gitmodules' AND startsWith(line, '[submodule ')
        GROUP BY name, month
    ),
    transitions AS
    (
        SELECT name, month,
               present - lagInFrame(present, 1, 0) OVER (PARTITION BY name ORDER BY month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS change
        FROM per_name
    )
SELECT month,
       sum(sum(change)) OVER (ORDER BY month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS submodules,
       countIf(change = 1) AS added,
       countIf(change = -1) AS removed,
       arrayStringConcat(arraySort(groupArrayIf(replaceRegexpOne(name, '^contrib/', ''), change = 1)), ' ') AS added_names,
       arrayStringConcat(arraySort(groupArrayIf(replaceRegexpOne(name, '^contrib/', ''), change = -1)), ' ') AS removed_names
FROM transitions
GROUP BY month
HAVING added > 0 OR removed > 0
ORDER BY month;
