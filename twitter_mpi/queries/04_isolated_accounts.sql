-- Accounts that appear in no edge at all: they follow nobody and nobody follows them. This is
-- the one question the edge table cannot answer by itself, which is why the vertex list is kept.
SELECT count() AS isolated
FROM twitter_mpi_vertices
WHERE id NOT IN (SELECT source FROM twitter_mpi_edges)
  AND id NOT IN (SELECT target FROM twitter_mpi_edges);
