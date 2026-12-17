-- The bus routes with the most stops and segments: relations of type route, whose members are the stop nodes and the ways the bus drives along.
SELECT id, name, network, ref,
       countEqual(members.role, 'stop') + countEqual(members.role, 'stop_entry_only') + countEqual(members.role, 'stop_exit_only') AS stops,
       countEqual(members.type, 'way') AS ways
FROM osm_relations WHERE type = 'route' AND route = 'bus'
ORDER BY stops DESC LIMIT 1000;
