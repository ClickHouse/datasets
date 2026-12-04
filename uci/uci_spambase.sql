-- Spambase (Hopkins, Reeber, Forman and Suermondt, Hewlett-Packard Labs, 1999): 4,601 emails,
-- 1,813 of them spam, as 57 word, character and capital-letter statistics.
--
--     SELECT is_spam, round(avg(word_freq_free), 3) AS free, round(avg(char_freq_dollar), 3) AS dollar,
--            round(avg(capital_run_length_average), 1) AS capitals
--     FROM datasets.uci_spambase GROUP BY is_spam
--
-- The non-spam came from the donors' own mailboxes at HP, which is why `word_freq_george` (George
-- Forman) and `word_freq_hp` are among the best predictors of not-spam: the dataset learns who
-- received the mail as much as what spam looks like. The six char_freq_ columns are named in the
-- source by the character itself - ; ( [ ! $ # - and here by its name.
ATTACH TABLE datasets.uci_spambase UUID 'b7d48ed2-47ea-541d-85db-4c8bbae19f80'
(
    row UInt16 COMMENT 'Line number in spambase.data, from 1',
    word_freq_make Float32, word_freq_address Float32, word_freq_all Float32, word_freq_3d Float32,
    word_freq_our Float32, word_freq_over Float32, word_freq_remove Float32, word_freq_internet Float32,
    word_freq_order Float32, word_freq_mail Float32, word_freq_receive Float32, word_freq_will Float32,
    word_freq_people Float32, word_freq_report Float32, word_freq_addresses Float32, word_freq_free Float32,
    word_freq_business Float32, word_freq_email Float32, word_freq_you Float32, word_freq_credit Float32,
    word_freq_your Float32, word_freq_font Float32, word_freq_000 Float32, word_freq_money Float32,
    word_freq_hp Float32, word_freq_hpl Float32, word_freq_george Float32, word_freq_650 Float32,
    word_freq_lab Float32, word_freq_labs Float32, word_freq_telnet Float32, word_freq_857 Float32,
    word_freq_data Float32, word_freq_415 Float32, word_freq_85 Float32, word_freq_technology Float32,
    word_freq_1999 Float32, word_freq_parts Float32, word_freq_pm Float32, word_freq_direct Float32,
    word_freq_cs Float32, word_freq_meeting Float32, word_freq_original Float32, word_freq_project Float32,
    word_freq_re Float32, word_freq_edu Float32, word_freq_table Float32, word_freq_conference Float32,
    char_freq_semicolon Float32 COMMENT ';',
    char_freq_parenthesis Float32 COMMENT '(',
    char_freq_bracket Float32 COMMENT '[',
    char_freq_exclamation Float32 COMMENT '!',
    char_freq_dollar Float32 COMMENT '$',
    char_freq_hash Float32 COMMENT '#',
    capital_run_length_average Float32 COMMENT 'Average length of uninterrupted runs of capital letters',
    capital_run_length_longest UInt16,
    capital_run_length_total UInt16,
    is_spam UInt8 COMMENT '1 spam, 0 not'
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
