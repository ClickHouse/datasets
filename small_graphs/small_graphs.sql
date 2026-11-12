-- Every graph on up to eleven vertices. All 1,031,291,298 of them, once each.
--
-- Not a sample and not a random selection: this is the complete list of unlabelled simple
-- graphs with at most eleven vertices, one row per isomorphism class. Two rows are never the
-- same graph drawn differently, and no graph of that size is missing. Beyond eleven it stops
-- being possible - twelve vertices is 165 billion graphs and thirteen is 50 trillion.
--
--     -- How many graphs on 11 vertices are connected, triangle-free and 3-regular?
--     SELECT count() FROM datasets.small_graphs
--     WHERE n = 11 AND components = 1 AND triangles = 0 AND min_degree = max_degree AND max_degree = 3
--
-- Generated with `geng` from Brendan McKay and Adolfo Piperno's **nauty**, which is the program
-- that defined what this list is, and annotated with `countg` from the same package. Every
-- count is checked against McKay's own published tables in small_graph_counts.
ATTACH TABLE datasets.small_graphs UUID '8d97b9e0-7dcc-5338-a6b8-04800ed67e66'
(
    n UInt8,                        -- vertices, 1 to 11
    -- The adjacency matrix as a bit set: bit `j*(j-1)/2 + i` is the edge (i, j) for i < j.
    -- Eleven vertices is 55 pairs, which is why this fits in a UInt64 and why the dataset
    -- stops where it does. bitCount(code) = edges.
    --
    -- The bits are *labelled*, and the labelling is the canonical one geng chose - low-degree
    -- vertices first - so a bit test asks about this drawing and not about the graph. Exactly
    -- one graph on each n has bit 0 set, the edge (0, 1), and it is the complete graph. The
    -- invariant columns below are what to ask isomorphism-invariant questions with.
    code UInt64,
    -- The same graph in **graph6**, which is the format every tool in this field reads and
    -- writes: one byte of n + 63, then the bits of `code` six to a character, most significant
    -- first, each offset by 63. Feed it to networkx, nauty, SageMath or igraph as it stands.
    g6 String,

    edges UInt8,
    min_degree UInt8,
    max_degree UInt8,
    components UInt8,
    -- Vertex connectivity: 0 if disconnected, 1 if it has a cut vertex, and so on. countg
    -- reports anything above 1 as 2, so this is 0, 1 or 2 and means "disconnected", "has a
    -- cut vertex", "2-connected or better".
    connectivity UInt8,
    bipartite UInt8,
    regular UInt8,
    eulerian UInt8,                 -- every degree even; says nothing about connectedness
    girth UInt8,                    -- length of the shortest cycle; 0 if there is none
    radius Int8,                    -- -1 when disconnected, where the distance is infinite
    diameter Int8,
    triangles UInt16,
    four_cycles UInt16,
    max_clique UInt8,
    max_independent_set UInt8,
    -- |Aut(G)|, the number of ways the graph maps to itself. n! / automorphisms is the number
    -- of *labelled* graphs this row stands for, which is how a count of unlabelled graphs is
    -- turned into a probability. Up to 11! = 39,916,800, for the empty and complete graphs.
    automorphisms UInt32,
    orbits UInt8                    -- vertex orbits under that group; 1 means vertex-transitive
)
ENGINE = MergeTree
-- Sorted the way the questions come: a size, then a shape. `n` first because almost every query
-- names one, then the two cheapest discriminators. `code` last makes the key unique, which
-- keeps the index granular at the bottom of the tree.
ORDER BY (n, edges, max_degree, code)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
