-- openFDA other/historicaldocument: OCR text of FDA press releases and talk papers since 1913.
ATTACH TABLE datasets.openfda_historical_documents UUID '6720d157-bb02-577a-b253-68db8fbaf8bb'
(
    year Int32 COMMENT 'Year of the publication of the document',
    doc_type LowCardinality(String) COMMENT 'Indicates the type of the historical document: Press Release or Talk Paper',
    num_of_pages Int32 COMMENT 'Number of pages in the document',
    text String COMMENT 'Text of the document'
)
ENGINE = MergeTree
ORDER BY (year, doc_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
