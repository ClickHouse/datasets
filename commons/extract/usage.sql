-- The GlobalUsage extension's `globalimagelinks` table: which page on which wiki uses each file.
SELECT gil_to AS file,
       gil_wiki AS wiki,
       gil_page_namespace_id AS namespace,
       gil_page_title AS title
FROM file('__FILE__', MySQLDump)
