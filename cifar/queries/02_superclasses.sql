-- CIFAR-100's twenty superclasses and the five fine classes inside each.
--
-- Every fine class belongs to exactly one coarse class, so the hierarchy is a fact of the data,
-- not a separate file: grouping the images reproduces it. Some groupings are natural (fish,
-- flowers, trees) and some are bookkeeping - vehicles_1 and vehicles_2 split ten vehicles in
-- two, and "large_man-made_outdoor_things" holds a bridge, a castle, a house, a road and a
-- skyscraper.
SELECT coarse_label, coarse_label_name, arraySort(groupUniqArray(label_name)) AS fine_classes
FROM cifar100
GROUP BY coarse_label, coarse_label_name
ORDER BY coarse_label;
