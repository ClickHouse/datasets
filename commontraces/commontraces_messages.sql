-- commontraces.org: every message of every trace, in order - what the user asked, what the model thought,
-- said and called, and what the tools returned.
ATTACH TABLE datasets.commontraces_messages UUID 'c1be73b7-fa1b-50c1-8833-297b31b56afe'
(
    trace_id String COMMENT 'commontraces.id',
    step UInt32 COMMENT 'Position in the trace, from 1',
    role LowCardinality(String) COMMENT 'user, assistant, tool (the result of a call) or system. Empty in an artifact, where content is a line of the file as it is',
    model LowCardinality(String) COMMENT 'The model that wrote the message, where the harness records it per message',
    content String CODEC(ZSTD(3)) COMMENT 'The text. Private details are replaced with placeholders like [EMAIL_1]',
    reasoning String CODEC(ZSTD(3)) COMMENT 'The thinking of the model before the message, where the harness keeps it. [redacted thinking] stands for thinking that the provider hid',
    tool_calls Array(Tuple(
        id String,
        name LowCardinality(String),
        arguments String)) CODEC(ZSTD(3)) COMMENT 'The tools the message calls. The arguments are JSON, except for tools that take plain text, like exec and apply_patch of codex',
    tool_call_id String COMMENT 'For a tool result: the id of the call it answers',
    tool_name LowCardinality(String) COMMENT 'For a tool result: the name of the tool, looked up from the call. Empty if the trace does not have the call',
    images UInt16 COMMENT 'Number of images attached, in commontraces_images',
    INDEX content_text(content) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(content)) GRANULARITY 1,
    INDEX reasoning_text(reasoning) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(reasoning)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (trace_id, step)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
