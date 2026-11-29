-- What is in the table: frames, systems and atoms by release archive.
--
-- The archives overlap by design - an OC20 S2EF frame is usually also a frame of an IS2RE
-- trajectory - so count within one source, not across them.
SELECT
    project,
    source,
    split,
    count() AS frames,
    uniqExact(system_id) AS systems,
    round(count() / uniqExact(system_id), 1) AS frames_per_system,
    round(avg(natoms), 1) AS avg_atoms,
    length(groupUniqArrayArray(elements)) AS elements_seen
FROM open_catalyst_frames
GROUP BY project, source, split
ORDER BY project, frames DESC;
