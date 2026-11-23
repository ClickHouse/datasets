-- Every file in every Go module, including the ones that did not become lines.
--
-- The inventory; `go_lines` is the corpus. Paths have the `<module>@<version>/` prefix
-- removed - note that prefix is the WHOLE module path and contains slashes, which is why it
-- is stripped by name rather than by component count.
--
-- A Go module zip is the repository subtree at that version, so unlike npm this really is
-- source: Go has no build step that produces a publishable artefact, and `go build` compiles
-- from exactly these files. What it does contain in quantity is GENERATED Go - protobuf
-- bindings, mocks, and cloud SDK surfaces produced from API specifications - which is why
-- one module here can be nine million lines.
ATTACH TABLE datasets.go_files UUID 'e285518a-db1e-532a-ae13-c0caf82c8da2'
(
    name String,
    version String,
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (name, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
