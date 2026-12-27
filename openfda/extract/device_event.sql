-- device/event: one file of MAUDE reports in `r` to four tables. extract.sh fills in the {conversions},
-- which convert.py derives from the table definitions.
INSERT INTO out_device_events SELECT {openfda_device_events} FROM r;
INSERT INTO out_device_event_devices SELECT {openfda_device_event_devices} FROM (SELECT mdr_report_key, arrayJoin(device) AS e FROM r);
INSERT INTO out_device_event_patients SELECT {openfda_device_event_patients} FROM (SELECT mdr_report_key, arrayJoin(patient) AS e FROM r);
INSERT INTO out_device_event_texts SELECT {openfda_device_event_texts} FROM (SELECT mdr_report_key, arrayJoin(mdr_text) AS e FROM r);
