-- GO annotations: which gene products have which GO terms, on what evidence, from the GO
-- Consortium's release - every GAF file in current.geneontology.org/annotations/gaf/ (model
-- organism databases and UniProt-based annotations for ~190 species). One row per annotation line.
ATTACH TABLE datasets.go_annotations UUID '1a00aec8-6599-58a3-b30d-87871e56605d'
(
    source_file LowCardinality(String) COMMENT 'The GAF file, e.g. HUMAN-uniprot.gaf.gz',
    db LowCardinality(String) COMMENT 'Database of the gene product: UniProtKB, MGI, FB, SGD, ...',
    object_id String,
    symbol String,
    qualifier LowCardinality(String) COMMENT 'Relation of product to term: enables, involved_in, located_in, part_of, ...; NOT| prefixed when negated',
    go_id String,
    references Array(String) COMMENT 'PMID:..., GO_REF:...',
    evidence LowCardinality(String) COMMENT 'Evidence code: EXP, IDA, IPI, IMP, IGI, IEP, ISS, IBA, IEA, TAS, NAS, IC, ND ...',
    with_from Array(String),
    aspect LowCardinality(String) COMMENT 'P (process), F (function) or C (component)',
    object_name String,
    synonyms Array(String),
    object_type LowCardinality(String) COMMENT 'protein, gene, ncRNA, ...',
    tax_ids Array(UInt32) COMMENT 'Taxon of the product; a second taxon for interacting organisms',
    date Date32,
    assigned_by LowCardinality(String),
    annotation_extension String,
    gene_product_form String
)
ENGINE = MergeTree
ORDER BY (go_id, db, object_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
