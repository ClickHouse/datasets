-- The web servers of 2012, straight from their own banners. `response` decodes the quoted-printable
-- the census stored, and the Server header is the first line that admits what is answering.
SELECT
    extract(response, 'Server: *([^\r\n]+)') AS server,
    count() AS hosts
FROM census2012_serviceprobes
WHERE port = 80 AND proto = 'tcp' AND probe = 'GetRequest' AND state = 'open' AND response_qp != ''
GROUP BY server
HAVING server != ''
ORDER BY hosts DESC
LIMIT 1000;
