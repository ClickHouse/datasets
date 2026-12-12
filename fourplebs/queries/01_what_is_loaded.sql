-- The eleven boards 4plebs archives, and the span of each.
--
-- The selection is not a sample of 4chan; it is what 4plebs chose to keep, and /pol/ dominates
-- because /pol/ is what people wanted archived. `first` is where each board's record begins,
-- which is when 4plebs started archiving it rather than when the board opened.
SELECT board, title, posts, threads, first, last,
       round(100 * with_file / posts, 1) AS pct_with_file,
       round(100 * deleted / posts, 2) AS pct_deleted
FROM fourplebs_boards FINAL
ORDER BY posts DESC;
