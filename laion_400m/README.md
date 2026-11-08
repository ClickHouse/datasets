# LAION-400M — 400 million image-text pairs with CLIP embeddings of both

400 million image-text pairs crawled from the web with CLIP ViT-B/32 embeddings of both the image and the
caption (512 dimensions), the image-caption similarity and an NSFW classification. A large-scale dataset for
vector search benchmarks and multimodal retrieval; no vector index is built (brute force over 400 M vectors).

- Source: https://laion.ai/blog/laion-400-open-dataset/ (embeddings and metadata at https://deploy.laion.ai/8f83b608504d46bb81708ec86e912220/embeddings/)
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `laion_400m` | 400 M | url, caption, NSFW, similarity, `image_embedding` and `text_embedding` Array(Float32) of 512 |

Image URLs are third-party links; many have gone offline since 2021.

## Example queries

See [`queries/`](queries/).
