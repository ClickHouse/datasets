# The AIS dataset is imported from the ClickHouse Cloud service that the upstream pipeline writes
# to; the import lives in cloud.sh. There is no direct-download path here any more.
#
# What used to be in this file fetched NOAA MarineCadastre's yearly CSV archives and parsed them
# into a US-only table with vessel metadata (name, IMO, call sign, type, dimensions, cargo code).
# It never ran. The Cloud copy supersedes it on both counts: it is global rather than US coastal,
# and it already contains MarineCadastre's 2024 data merged in under
# `data_source = 'marinecadastre'`. The vessel metadata columns are the one thing lost in the
# trade - the upstream schema keeps only names, in `ais_vessel_names`.
