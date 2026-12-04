-- Who wrote MNIST: Census Bureau staff and high-school students, split by writer.
--
-- The writer columns come from QMNIST, which traced each MNIST image back to its NIST form.
-- Training and test each hold about half staff and half students, but never the same people:
-- MNIST cut the writers into ranges, so every test image is by someone the training set never saw.
SELECT split,
       if(hsf_series = 4, 'students', 'staff') AS writers,
       count() AS images,
       uniqExact(writer_id) AS people,
       min(writer_id) AS first_writer,
       max(writer_id) AS last_writer,
       round(images / people) AS images_per_person
FROM mnist
GROUP BY split, writers
ORDER BY split DESC, writers;
