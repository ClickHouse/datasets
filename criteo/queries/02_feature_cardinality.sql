-- Cardinality of each categorical feature (approximate).
SELECT uniq(icat1), uniq(icat2), uniq(icat3), uniq(icat4), uniq(icat5), uniq(icat6), uniq(icat7), uniq(icat8), uniq(icat9), uniq(icat10), uniq(icat11), uniq(icat12), uniq(icat13) FROM criteo WHERE date = '2015-02-15';
