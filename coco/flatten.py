"""Turns one COCO annotation file into JSONEachRow, one element per line, with fixed shapes.

    python3 -I flatten.py <kind> <archive.zip> <member> <count file>  >  rows.jsonl

COCO's JSON is a single document per file - 470 MB for the training instances, 1.1 GB for the
stuff annotations - and its `segmentation` field changes type with `iscrowd`: a list of polygons
for an ordinary object, an RLE object for a crowd. ClickHouse would have to read each file as one
string and fight the union type; Python reads the document once and emits rows whose every field
has one type, which the loader then parses with a declared structure. Nothing is inferred.

The member is read straight out of the zip, so nothing is unpacked to disk. The number of
elements the source holds is written to <count file>, and the loader compares it with the rows
that actually arrived in the table.

kinds:
  images      the `images` array: id, file_name, width, height, license, urls, date_captured
  instances   `annotations` of instances_*.json, segmentation split into polygons / RLE
  keypoints   `annotations` of person_keypoints_*.json: id, keypoints, num_keypoints
  captions    `annotations` of captions_*.json
  stuff       `annotations` of stuff_*.json; the RLE there is the compressed string form
  panoptic    one row per entry of `segments_info`, with the image it belongs to
  panoptic_images  one row per panoptic annotation: the image and the name of its mask PNG
  categories  the `categories` array, keypoint names and skeleton where present
  licenses    the `licenses` array
"""
import json
import sys
import zipfile


def polygons_or_rle(seg):
    """-> (polygons, rle_counts, rle_size, rle_string). Exactly one form is non-empty."""
    if isinstance(seg, list):
        return seg, [], [], ''
    counts = seg['counts']
    if isinstance(counts, str):
        return [], [], seg['size'], counts
    return [], counts, seg['size'], ''


def rows(kind, doc):
    if kind == 'images':
        for i in doc['images']:
            yield {'id': i['id'], 'file_name': i['file_name'], 'width': i['width'],
                   'height': i['height'], 'license': i['license'],
                   'flickr_url': i.get('flickr_url', ''), 'coco_url': i.get('coco_url', ''),
                   'date_captured': i.get('date_captured', '')}
    elif kind in ('instances', 'stuff'):
        for a in doc['annotations']:
            poly, counts, size, rle = polygons_or_rle(a['segmentation'])
            r = {'id': a['id'], 'image_id': a['image_id'], 'category_id': a['category_id'],
                 'iscrowd': a['iscrowd'], 'area': a['area'], 'bbox': a['bbox'], 'rle_size': size}
            if kind == 'instances':
                r['polygons'] = poly
                r['rle_counts'] = counts
                if rle:
                    raise ValueError('compressed RLE in an instances file, annotation %d' % a['id'])
            else:
                if poly or counts:
                    raise ValueError('stuff annotation %d is not compressed RLE' % a['id'])
                r['rle'] = rle
            yield r
    elif kind == 'keypoints':
        for a in doc['annotations']:
            yield {'id': a['id'], 'keypoints': a['keypoints'], 'num_keypoints': a['num_keypoints']}
    elif kind == 'captions':
        for a in doc['annotations']:
            yield {'id': a['id'], 'image_id': a['image_id'], 'caption': a['caption']}
    elif kind == 'panoptic':
        for a in doc['annotations']:
            for s in a['segments_info']:
                yield {'image_id': a['image_id'], 'file_name': a['file_name'], 'id': s['id'],
                       'category_id': s['category_id'], 'iscrowd': s['iscrowd'],
                       'area': s['area'], 'bbox': s['bbox']}
    elif kind == 'panoptic_images':
        for a in doc['annotations']:
            yield {'image_id': a['image_id'], 'file_name': a['file_name']}
    elif kind == 'categories':
        for c in doc['categories']:
            yield {'id': c['id'], 'name': c['name'], 'supercategory': c.get('supercategory', ''),
                   'isthing': c.get('isthing', -1), 'keypoints': c.get('keypoints', []),
                   'skeleton': c.get('skeleton', [])}
    elif kind == 'licenses':
        for l in doc['licenses']:
            yield {'id': l['id'], 'name': l['name'], 'url': l['url']}
    else:
        raise SystemExit('unknown kind: ' + kind)


def main():
    kind, archive, member, count_file = sys.argv[1:5]
    with zipfile.ZipFile(archive) as z, z.open(member) as f:
        doc = json.load(f)
    n = 0
    out = sys.stdout
    for r in rows(kind, doc):
        out.write(json.dumps(r, ensure_ascii=False, separators=(',', ':')))
        out.write('\n')
        n += 1
    with open(count_file, 'w') as c:
        c.write('%d\n' % n)


if __name__ == '__main__':
    main()
