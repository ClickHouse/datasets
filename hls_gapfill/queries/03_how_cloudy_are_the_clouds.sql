-- The cloud masks are not evenly spread, and the source warns about it.
--
-- `bin` is the source's own decile of coverage. The validation masks were deliberately equalised
-- across the ten bins; the training masks were left as the sky produced them, and the sky is
-- bimodal - 30% of them blank 90% of the chip or more, 11% blank under 10%, and the middle is
-- thin. So training is weighted towards the hard end and the equalised validation set is not.
-- Train on the raw distribution and your validation score will flatter you, because validation
-- asks about near-total cover a third as often as training does.
--
-- Only the 20,048 training masks were published - the 1,600 validation ones appear in the
-- source's catalogue with no files behind them - so what this shows is the skewed half.
SELECT
    bin,
    count() AS masks,
    round(100 * count() / (SELECT count() FROM hls_gapfill_cloud_masks), 1) AS pct,
    round(min(cloud_pct), 4) AS min_coverage,
    round(max(cloud_pct), 4) AS max_coverage,
    round(avg(cloud_pixels)) AS avg_cloudy_pixels
FROM hls_gapfill_cloud_masks
GROUP BY bin
ORDER BY min_coverage;
