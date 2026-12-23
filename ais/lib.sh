# The AIS dataset is imported from the ClickHouse Cloud service that the upstream pipeline writes
# to; the import lives in cloud.sh. There is no direct-download path here any more.
#
# What used to be in this file fetched NOAA MarineCadastre's yearly CSV archives and parsed them
# into a US-only table with vessel metadata (name, IMO, call sign, type, dimensions, cargo code).
# It never ran. The Cloud copy supersedes it on both counts: it is global rather than US coastal,
# and it already contains MarineCadastre's 2024 data merged in under
# `data_source = 'marinecadastre'`. The vessel metadata columns are lost in the trade - the
# upstream schema keeps only names, in `ais_vessel_names`.
#
# `ais_positions` on the writer was still created for those archives when the Cloud copy went into it.
# Columns are matched by name, so `msg_type` and `data_source`, which it did not have, were dropped
# without an error, and vessel_name, imo, call_sign, vessel_type, length, width, draft, cargo and
# transceiver_class are empty in all 18.6 billion rows. The definition here has the columns with data.
# To get the two back, the table has to be created again with them and imported again.
