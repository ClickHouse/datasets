-- commontraces.org: real sessions of coding agents that their users gave to the public domain. One row
-- per trace, from the site's index. The sessions themselves are in commontraces_messages.
ATTACH TABLE datasets.commontraces UUID '61d50b29-828f-5be2-840d-6134a0b88f6f'
(
    id String COMMENT 'The trace, as in the address of its page',
    kind LowCardinality(String) COMMENT 'trace, or artifact for an upload that is not in the common format',
    title String COMMENT 'Written by the contributor, often with the help of the agent',
    notes String COMMENT 'What the contributor says about the session: what worked, what went wrong',
    outcome LowCardinality(String) COMMENT 'worked, partly, failed or unsure, by the contributor. Most are unsure, which is also what an unattended upload gets',
    harness LowCardinality(String) COMMENT 'The agent program: claude-code, codex, opencode, ... Empty for an artifact',
    model LowCardinality(String) COMMENT 'Main model of the session, spelled as the harness does. Empty if unknown',
    steps UInt32 COMMENT 'Number of messages, tool results included',
    pictures UInt32 COMMENT 'Number of images in commontraces_images',
    bytes UInt32 COMMENT 'Length of the trace as JSONL, with the images in base64',
    published DateTime('UTC') COMMENT 'When it was made public. The messages themselves carry no time',
    feedback Array(Tuple(
        step Nullable(UInt32),
        verdict LowCardinality(String),
        text String)) COMMENT 'What visitors of the site said about the trace, or about one step of it',
    file String COMMENT 'Address of the original JSONL file',
    url String ALIAS concat('https://commontraces.org/item/', id) COMMENT 'The page of the trace'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
