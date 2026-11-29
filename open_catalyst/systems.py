"""Turns the OC20 and OC22 mapping pickles into JSONEachRow rows of open_catalyst_systems.

    python3 -E -P systems.py oc20_data_mapping.pkl mapping_adslab_slab.pkl oc20_ref.pkl oc22_metadata.pkl

The pickles hold plain dicts, tuples and numpy float64 scalars. The unpickler refuses every global
but numpy's scalar and dtype, so a pickle cannot run code here, and a file that needs anything
else fails instead of loading.
"""
import json, pickle, sys

import numpy as np

ALLOWED = {('numpy.core.multiarray', 'scalar'), ('numpy._core.multiarray', 'scalar'), ('numpy', 'dtype')}


class Restricted(pickle.Unpickler):
    def find_class(self, module, name):
        if (module, name) not in ALLOWED:
            raise pickle.UnpicklingError('refusing to load %s.%s' % (module, name))
        return np.dtype if name == 'dtype' else np._core.multiarray.scalar


def load(path):
    with open(path, 'rb') as f:
        return Restricted(f).load()


def fl(x):
    return None if x is None else float(x)


mapping, adslab_slab, ref, oc22 = (load(p) for p in sys.argv[1:5])
out = sys.stdout
n20 = n22 = 0
known20 = {'bulk_id', 'ads_id', 'bulk_mpid', 'bulk_symbols', 'ads_symbols', 'miller_index', 'shift', 'top',
           'adsorption_site', 'class', 'anomaly', 'split'}
for sid, m in mapping.items():
    extra = set(m) - known20
    if extra:
        sys.exit('systems.py: OC20 %s has keys the loader does not know: %s' % (sid, sorted(extra)))
    out.write(json.dumps({
        'project': 'OC20', 'system_id': sid, 'sid': None, 'split': m.get('split', ''),
        'bulk_id': str(m['bulk_id']), 'bulk_mpid': m.get('bulk_mpid', ''), 'bulk_symbols': m.get('bulk_symbols', ''),
        'ads_id': m.get('ads_id'), 'ads_symbols': m.get('ads_symbols', ''), 'nads': None,
        'miller_index': [int(i) for i in m.get('miller_index', ())],
        'shift': fl(m.get('shift')), 'top': m.get('top'),
        'adsorption_site': [[float(c) for c in s] for s in m.get('adsorption_site', ())],
        'material_class': m.get('class'), 'anomaly': m.get('anomaly'),
        'slab_system_id': adslab_slab.get(sid, ''), 'reference_energy': fl(ref.get(sid)),
    }) + '\n')
    n20 += 1
# Systems in the slab mapping or the reference file but not in the data mapping would be lost.
missing = (set(adslab_slab) | set(ref)) - set(mapping)
if missing:
    sys.exit('systems.py: %d OC20 systems are in mapping_adslab_slab/oc20_ref but not in the data mapping, e.g. %s'
             % (len(missing), sorted(missing)[:3]))

known22 = {'bulk_id', 'miller_index', 'nads', 'traj_id', 'bulk_symbols', 'slab_sid', 'ads_symbols'}


def name22(sid):
    m = oc22.get(sid)
    return (m.get('traj_id') or str(sid)) if m else str(sid)


for sid, m in oc22.items():
    extra = set(m) - known22
    if extra:
        sys.exit('systems.py: OC22 %s has keys the loader does not know: %s' % (sid, sorted(extra)))
    slab = m.get('slab_sid')
    out.write(json.dumps({
        'project': 'OC22', 'system_id': name22(sid), 'sid': int(sid), 'split': '',
        'bulk_id': m.get('bulk_id', ''), 'bulk_mpid': m.get('bulk_id', ''), 'bulk_symbols': m.get('bulk_symbols', ''),
        'ads_id': None, 'ads_symbols': m.get('ads_symbols', ''), 'nads': m.get('nads'),
        'miller_index': [int(i) for i in m.get('miller_index', ())],
        'shift': None, 'top': None, 'adsorption_site': [], 'material_class': None, 'anomaly': None,
        'slab_system_id': '' if slab is None else name22(slab), 'reference_energy': None,
    }) + '\n')
    n22 += 1
print('systems.py: %d OC20 and %d OC22 systems' % (n20, n22), file=sys.stderr)
