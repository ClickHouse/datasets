#!/usr/bin/env python3
"""One Federal Reserve Data Download Program release zip -> TSV on stdout.

    convert.py <zip> <release> series|observations|codes

The DDP publishes each release as a zip holding SDMX-ML: `<REL>_data.xml` with the series and
their observations, and `<REL>_struct.xml` with the code lists that name the dimensions. The data
file is up to 620 MB (Z.1, the financial accounts), so it is parsed with iterparse and each
series is cleared from the tree as it is finished - the whole of the DDP is 1.2 GB of XML and
none of it needs to be resident.

Three things are decided here rather than in SQL.

`value` is NULL whenever OBS_STATUS is not 'A'. The Board writes a sentinel in OBS_VALUE for a
figure it does not have, and the sentinel is -9999 in most releases and -999999 in H.4.1, which
is exactly the kind of difference that a numeric filter misses: as a rate, -9999 is not an
outlier that an eye would catch in an aggregate. Of 15.1 million observations, 1.22 million carry
a non-normal status and every one of them is a sentinel. Forty-nine rows have -9999 with status
'A' - in Z.1 that is a genuine -$9,999 million - and those are kept, which is why the rule is
about the status rather than about the number.

The attributes of a series differ by release: H.15 has instrument and maturity, Z.1 has sector
and instrument and a prefix, the loan officer survey has bank size and loan type. They go into a
JSON object and become a Map, as in the BLS dataset, because there is no common set to make
columns out of.

The descriptions are annotations rather than attributes - a Short Description and a Long
Description per series, each a type/text pair - and they are the only readable text here.
"""

import json
import sys
import zipfile
import xml.etree.ElementTree as ET

NS_FRB = '{http://www.federalreserve.gov/structure/compact/common}'
NS_COMMON = '{http://www.SDMX.org/resources/SDMXML/schemas/v1_0/common}'
NS_STRUCT = '{http://www.SDMX.org/resources/SDMXML/schemas/v1_0/structure}'

# Attributes that become columns of frb_series; everything else goes into attrs.
NAMED = {'SERIES_NAME', 'FREQ', 'UNIT', 'UNIT_MULT'}


def tsv(s):
    """TabSeparated escaping. The fields here are names and descriptions out of XML, so they can
    contain anything except a tab that the parser has already turned into a character."""
    return (s.replace('\\', '\\\\').replace('\t', '\\t')
             .replace('\n', '\\n').replace('\r', '\\r'))


def localname(tag):
    return tag.rsplit('}', 1)[-1]


def series_and_obs(zf, release, want):
    out = sys.stdout
    with zf.open(f'{release}_data.xml') as fh:
        for event, el in ET.iterparse(fh, events=('end',)):
            if localname(el.tag) != 'Series':
                continue
            a = el.attrib
            name = a.get('SERIES_NAME', '')
            if not name:
                el.clear()
                continue
            if want == 'series':
                short = long_ = ''
                for ann in el.iter(NS_COMMON + 'Annotation'):
                    t = ann.findtext(NS_COMMON + 'AnnotationType') or ''
                    x = ann.findtext(NS_COMMON + 'AnnotationText') or ''
                    if t == 'Short Description':
                        short = x
                    elif t == 'Long Description':
                        long_ = x
                attrs = {k: v for k, v in a.items() if k not in NAMED and v != ''}
                out.write('\t'.join((
                    release, tsv(name), tsv(short), tsv(long_),
                    a.get('FREQ', ''), tsv(a.get('UNIT', '')), a.get('UNIT_MULT', ''),
                    tsv(json.dumps(attrs, sort_keys=True)))) + '\n')
            else:
                for obs in el:
                    if localname(obs.tag) != 'Obs':
                        continue
                    o = obs.attrib
                    status = o.get('OBS_STATUS', '')
                    value = o.get('OBS_VALUE', '')
                    # The sentinel rule: a status other than 'A' means the Board has no figure,
                    # whatever number it wrote in its place.
                    out.write('\t'.join((
                        release, tsv(name), o.get('TIME_PERIOD', ''),
                        value if status == 'A' and value != '' else '\\N',
                        status)) + '\n')
            el.clear()


def codes(zf, release):
    out = sys.stdout
    try:
        fh = zf.open(f'{release}_struct.xml')
    except KeyError:
        return
    with fh:
        for event, el in ET.iterparse(fh, events=('end',)):
            if el.tag != NS_STRUCT + 'CodeList':
                continue
            cl = el.get('id', '')
            listname = el.findtext(NS_STRUCT + 'Name') or ''
            for code in el.findall(NS_STRUCT + 'Code'):
                out.write('\t'.join((
                    release, tsv(cl), tsv(listname),
                    tsv(code.get('value', '')),
                    tsv(code.findtext(NS_STRUCT + 'Description') or ''))) + '\n')
            el.clear()


def main():
    path, release, what = sys.argv[1], sys.argv[2], sys.argv[3]
    with zipfile.ZipFile(path) as zf:
        if what == 'codes':
            codes(zf, release)
        else:
            series_and_obs(zf, release, what)


if __name__ == '__main__':
    main()
