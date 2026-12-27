"""Which table a file of the archive belongs to. The same table has had several names over the years."""
import re

ALIAS = {
    'PREDISPATCHPRICESENSITIVITIE_D': 'PREDISPATCHPRICESENSITIVITIES_D',
    'PREDISPATCHINTERCONNECTR_SENS_D': 'PREDISPATCHINTERSENSITIVITIES_D',
    'P5MINSCENARIODEMAND': 'P5MIN_SCENARIODEMAND',
    'P5MINSCENARIODEMANDTRK': 'P5MIN_SCENARIODEMANDTRK',
}
# Pre-dispatch results that come twice: every run (PREDISP_ALL_DATA) and only the newest run for each
# interval. The second kind was X_D until 2024-07 and is plain X, in DATA, since 2024-08.
NEWEST_RUN = {'PREDISPATCHCONSTRAINT', 'PREDISPATCHREGIONSUM', 'PREDISPATCHINTERCONNECTORRES', 'PREDISPATCHLOAD',
              'PREDISPATCHPRICE', 'PREDISPATCHPRICESENSITIVITIES', 'PREDISPATCHINTERSENSITIVITIES', 'PREDISPATCH_FCAS_REQ'}


def table_of(folder, name, month):
    """None for a file that repeats another one."""
    if folder == 'P5MIN_ALL_DATA': return None  # the same rows as the P5MIN files of DATA
    name = ALIAS.get(name, name)
    # Bids for five-minute settlement: the new table came in March 2021 under the name of the old one.
    if month >= '2021_03' and re.fullmatch(r'BIDPEROFFER[12]?', name): return 'BIDOFFERPERIOD'
    if month >= '2021_03' and name == 'MNSP_PEROFFER': return 'MNSP_BIDOFFERPERIOD'
    m = re.fullmatch(r'(P5MIN_CONSTRAINTSOLUTION|PREDISPATCHCONSTRAINT|PREDISPATCHLOAD|PREDISPATCH_FCAS_REQ|BIDPEROFFER)[1-4]', name)
    if m: return m.group(1)  # cut in pieces for size
    # In these months the file for the newest run has all of them, and there is no other file with them.
    if name == 'PREDISPATCH_FCAS_REQ_D' and '2022_04' <= month <= '2024_07': return 'PREDISPATCH_FCAS_REQ'
    if folder == 'DATA' and name in NEWEST_RUN and month >= '2024_08': return name + '_D'
    return name


def model_of(table):
    """The table of AEMO's data model that describes it."""
    return table[:-2] if table.endswith('_D') and table[:-2] in NEWEST_RUN else table
