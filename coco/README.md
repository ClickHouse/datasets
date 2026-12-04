# coco — Microsoft COCO 2017, every image and every annotation

The benchmark that object detection, instance segmentation, keypoint estimation and image
captioning have been measured on since 2014, with the photographs in the table rather than a link
to them. All four image splits of the 2017 release, each JPEG byte for byte as published, and
every annotation set released for them: objects with boxes, outlines and person keypoints;
captions; stuff regions; and the panoptic segmentation.

- Source: [cocodataset.org](https://cocodataset.org), downloaded from `images.cocodataset.org`
  (Lin et al., *Microsoft COCO: Common Objects in Context*, 2014; Caesar et al., *COCO-Stuff*,
  2018; Kirillov et al., *Panoptic Segmentation*, 2019)
- License: annotations [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); each image keeps
  the licence of its Flickr owner, which for most of them is non-commercial. See below.
- Size: 287,360 images, 43.65 GiB of JPEG; 896,782 objects, 616,767 captions

## Tables

| Table | Rows | Description |
|---|---|---|
| `coco_images` | 287,360 | one image: the JPEG, its split, size, licence and URLs |
| `coco_annotations` | 896,782 | one object on a train or val image: category, box, polygons or crowd mask, keypoints for people |
| `coco_captions` | 616,767 | one human-written sentence describing a train or val image |
| `coco_stuff` | 780,259 | one stuff region (sky, grass, wall) of a train or val image, as a compressed RLE mask |
| `coco_panoptic_segments` | 1,386,712 | one segment of the panoptic segmentation, thing or stuff |
| `coco_panoptic_masks` | 123,287 | the panoptic mask of a train or val image, the PNG as published |
| `coco_categories` | 305 | the instance, stuff and panoptic vocabularies, keypoint names and skeleton |
| `coco_licenses` | 8 | the image licences |

The image id joins everything: `coco_annotations.image_id = coco_images.id`, and so on for the
other tables. It is unique across all four splits.

| Split | Images | Annotated |
|---|---|---|
| `train` | 118,287 | objects, keypoints, captions, stuff, panoptic |
| `val` | 5,000 | the same |
| `test` | 40,670 | none published; 20,288 of them are test-dev (`test_dev`), the half the evaluation server reports publicly |
| `unlabeled` | 123,403 | none, by design |

## The image is in the row

`image` is the JPEG as the zip on `images.cocodataset.org` ships it, 163 KB on average, so it writes
straight back out:

```sql
SELECT image FROM datasets.coco_images WHERE id = 139 INTO OUTFILE '000000000139.jpg' FORMAT RawBLOB
```

ClickHouse cannot decode JPEG, so unlike `eurosat` or `mnist` the pixels are not reachable from
SQL - the point is that the images and their annotations are one query apart, and a training set
can be selected by its annotations and exported in a single statement.

`width` and `height` are the source's metadata, and the loader also read the header of every one
of the images and refused a split in which the two disagreed: none did. Two things came out of
those headers that are worth knowing before training on this:

- **Not every image is colour.** 492 of the images are greyscale - `components = 1`, one
  channel rather than three - and a pipeline that assumes RGB fails on them, which is why so many
  COCO loaders carry a `.convert('RGB')`.
- **Not every `.jpg` is a JPEG.** Three are PNGs under `.jpg` names in the published zips:
  `train2017/000000320612.jpg` (500 × 375 RGB) and, in unlabeled2017, `000000286535.jpg` and
  `000000347614.jpg`. `format` says which; anything that dispatches on the file extension
  misreads them.

## Objects, and the two shapes of a segmentation

`coco_annotations` is the instances JSON, with the person keypoints folded in rather than given a
table of their own: `person_keypoints_*.json` holds exactly the person rows of `instances_*.json`
- the same ids, images, boxes and polygons - and adds the keypoints. The one difference between
the two files is `area`, which the keypoint file prints to five decimals
(`47803.27955` against `47803.279549999985`); the table keeps the instances value.

What a segmentation is depends on `iscrowd`:

- **An ordinary object** (`iscrowd = 0`) is one or more polygons in `polygons`, each a flat
  `[x1, y1, x2, y2, ...]` list in pixels. An object cut in two by something in front of it has two.
- **A crowd** (`iscrowd = 1`) is a mass of objects too dense to outline one by one - a stand of
  spectators, a bunch of bananas - and is a run-length mask over the whole image instead:
  `rle_counts` are alternating runs of background and foreground, column-major, over an image of
  `rle_size = [height, width]`. 10,498 objects, 1.2%, are crowds. The evaluation ignores
  detections that land on one.

`bbox` is `[x, y, width, height]` from the top-left corner - not two corners, which is the single
most common bug in code that reads COCO.

```sql
-- Small, medium and large by COCO's own thresholds - the AP_S, AP_M and AP_L of every detection paper.
SELECT multiIf(area < 32 * 32, 'small', area < 96 * 96, 'medium', 'large') AS size, count()
FROM datasets.coco_annotations WHERE NOT iscrowd GROUP BY size
```

41.8% of objects are small, under 32 × 32 pixels, which is most of why small-object AP is
always the worst of the three.

Not every annotated image has an object: 1,069 of the 123,287 train and val images have
captions and a panoptic mask but no row here. A
loader that builds its image list from the annotations rather than from `coco_images` skips them.

The category distribution is the other thing to know before training on this: `person` alone is
273,469 objects, 30.5% of all of them, on 66,808 images. `car` is next at 5.1%.

## Keypoints

For `category_id = 1`, `keypoints` is 51 numbers: seventeen `(x, y, visibility)` triples in the
order of `coco_categories.keypoints` for person - nose, eyes, ears, shoulders, elbows, wrists,
hips, knees, ankles. Visibility is 0 for not labelled, 1 for labelled but hidden, 2 for visible,
and `num_keypoints` counts the non-zero ones. `skeleton` lists the pairs to draw between them,
1-based. Shoulders are the keypoints most often visible and ankles the least, because so many
people in COCO are cut off by the frame (`queries/06`).

## Stuff and panoptic

Things are countable; stuff is not. `coco_stuff` labels the regions the instance annotations leave
alone - 91 categories of sky, grass, road, wall, plus 183 `other` for every pixel that belongs to a
thing - always as masks, in the compressed RLE string form of the COCO API: pass `rle` and
`rle_size` to `pycocotools.mask.decode`. The release also draws the same masks as PNGs
(`stuff_*_pixelmaps.zip`); they are a rendering of these rows and are not loaded.

The panoptic segmentation combines the two into one non-overlapping partition of each image.
`coco_panoptic_masks.mask` is an RGB PNG in which a pixel of colour `(r, g, b)` belongs to the
segment with `id = r + 256 g + 65536 b` in `coco_panoptic_segments`. Its 133 categories are a
vocabulary of their own: the 80 things keep their ids, but the stuff was merged into 53 coarser
classes, some numbered 184-200 and found nowhere else. `coco_categories.source` keeps the three
vocabularies apart; join on it.

## Licence

The annotations are CC BY 4.0. The images are not COCO's to licence: each is a Flickr photograph
under the licence its owner chose, recorded per image in `license`:

| Licence | Images | Share |
|---|---|---|
| [CC BY-NC-SA 2.0](http://creativecommons.org/licenses/by-nc-sa/2.0/) | 79,293 | 27.6% |
| [CC BY-NC-ND 2.0](http://creativecommons.org/licenses/by-nc-nd/2.0/) | 78,578 | 27.3% |
| [CC BY 2.0](http://creativecommons.org/licenses/by/2.0/) | 47,426 | 16.5% |
| [CC BY-NC 2.0](http://creativecommons.org/licenses/by-nc/2.0/) | 40,208 | 14.0% |
| [CC BY-SA 2.0](http://creativecommons.org/licenses/by-sa/2.0/) | 26,291 | 9.1% |
| [CC BY-ND 2.0](http://creativecommons.org/licenses/by-nd/2.0/) | 14,492 | 5.0% |
| [No known copyright restrictions](http://flickr.com/commons/usage/) | 1,072 | 0.4% |

The eighth, United States Government Work, is listed in `coco_licenses` and used by no image.

The three non-commercial licences cover 68.9% of the images, so the images as a whole are not
usable commercially. They are catalogued here under this collection's policy for
non-commercial data: redistributed unchanged, under the terms they came with, with the licence of
every image in its row. Using an image means meeting the terms of its own licence - attribution,
from `flickr_url`, for all of the CC ones.

## Loading

`populate/run.sh` downloads the nine zips (49.5 GB) and reads everything where it lies: the JPEGs
and panoptic PNGs straight out of their zips with ClickHouse's archive support
(`file('train2017.zip :: train2017/*.jpg', RawBLOB)`), the JSON through `flatten.py`, which turns
each single-document file into rows of one fixed shape. Each image split is staged, checked
against the image info the source publishes for it, and swapped in as one partition; each
annotation table is rebuilt whole and checked against the number of elements in its JSON. A
split that is already complete is skipped. The full load takes about 25 minutes on the writer: ten to download at 80-100 MB/s, fifteen to load.

The release is frozen, so there is no update script; `monitor/run.sh` checks every count exactly,
and that every annotation sits on an image of the split it names.
