-- Mushroom (Schlimmer, 1987): 8,124 hypothetical gilled mushrooms of 23 species of Agaricus and
-- Lepiota, from The Audubon Society Field Guide, each edible or poisonous.
--
--     -- Odor alone nearly decides it.
--     SELECT odor, countIf(class = 'e') AS edible, countIf(class = 'p') AS poisonous
--     FROM datasets.uci_mushroom GROUP BY odor ORDER BY poisonous DESC
--
-- Every value is the one-letter code the source uses; each column's COMMENT gives the key, as
-- agaricus-lepiota.names does. "Poisonous" includes the guide's "unknown edibility, not
-- recommended". stalk_root is missing ('?' in the source) for 2,480 mushrooms and is NULL here.
ATTACH TABLE datasets.uci_mushroom UUID '07bcc86d-eb50-5e23-9ee9-2e245a667468'
(
    row UInt16 COMMENT 'Line number in agaricus-lepiota.data, from 1',
    class LowCardinality(String) COMMENT 'e edible (4,208), p poisonous (3,916)',
    cap_shape LowCardinality(String) COMMENT 'b bell, c conical, x convex, f flat, k knobbed, s sunken',
    cap_surface LowCardinality(String) COMMENT 'f fibrous, g grooves, y scaly, s smooth',
    cap_color LowCardinality(String) COMMENT 'n brown, b buff, c cinnamon, g gray, r green, p pink, u purple, e red, w white, y yellow',
    bruises LowCardinality(String) COMMENT 't bruises, f no',
    odor LowCardinality(String) COMMENT 'a almond, l anise, c creosote, y fishy, f foul, m musty, n none, p pungent, s spicy',
    gill_attachment LowCardinality(String) COMMENT 'a attached, d descending, f free, n notched',
    gill_spacing LowCardinality(String) COMMENT 'c close, w crowded, d distant',
    gill_size LowCardinality(String) COMMENT 'b broad, n narrow',
    gill_color LowCardinality(String) COMMENT 'k black, n brown, b buff, h chocolate, g gray, r green, o orange, p pink, u purple, e red, w white, y yellow',
    stalk_shape LowCardinality(String) COMMENT 'e enlarging, t tapering',
    stalk_root LowCardinality(Nullable(String)) COMMENT 'b bulbous, c club, u cup, e equal, z rhizomorphs, r rooted; NULL where the source has ?',
    stalk_surface_above_ring LowCardinality(String) COMMENT 'f fibrous, y scaly, k silky, s smooth',
    stalk_surface_below_ring LowCardinality(String) COMMENT 'f fibrous, y scaly, k silky, s smooth',
    stalk_color_above_ring LowCardinality(String) COMMENT 'n brown, b buff, c cinnamon, g gray, o orange, p pink, e red, w white, y yellow',
    stalk_color_below_ring LowCardinality(String) COMMENT 'n brown, b buff, c cinnamon, g gray, o orange, p pink, e red, w white, y yellow',
    veil_type LowCardinality(String) COMMENT 'p partial, u universal - only p occurs',
    veil_color LowCardinality(String) COMMENT 'n brown, o orange, w white, y yellow',
    ring_number LowCardinality(String) COMMENT 'n none, o one, t two',
    ring_type LowCardinality(String) COMMENT 'c cobwebby, e evanescent, f flaring, l large, n none, p pendant, s sheathing, z zone',
    spore_print_color LowCardinality(String) COMMENT 'k black, n brown, b buff, h chocolate, r green, o orange, u purple, w white, y yellow',
    population LowCardinality(String) COMMENT 'a abundant, c clustered, n numerous, s scattered, v several, y solitary',
    habitat LowCardinality(String) COMMENT 'g grasses, l leaves, m meadows, p paths, u urban, w waste, d woods'
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
