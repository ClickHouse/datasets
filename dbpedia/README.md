# DBpedia with OpenAI embeddings — a million Wikipedia abstracts as 1536-dimension vectors

One million Wikipedia article abstracts (DBpedia entities) with 1536-dimensional embeddings produced by
OpenAI `text-embedding-3-large`. A small, convenient dataset for vector similarity search and RAG demos.
The table has an HNSW vector similarity index, so `ORDER BY cosineDistance(vector, ...) LIMIT n` uses
approximate nearest neighbour search.

- Source: https://huggingface.co/datasets/Qdrant/dbpedia-entities-openai3-text-embedding-3-large-1536-1M
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `dbpedia` | 1 M | id, title, text, `vector` Array(Float32) of 1536 elements |

To search with your own text, embed it with the same model and pass the array as a query parameter:
`ORDER BY cosineDistance(vector, {v:Array(Float32)})`.

## Example queries

See [`queries/`](queries/).
