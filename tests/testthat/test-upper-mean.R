test_that("upper means match object features without reindexing sparse labels", {
  x <- new_sg_image(array(c(1:8, 1, 2, 3, 10, 8, 8, 8, 0), c(2, 4, 2)),
                    channels = c("A", "B"), id = "tile")
  m <- new_sg_mask(matrix(c(rep(9L, 4), rep(3L, 3), 0L), 2), image_id = "tile")
  out <- sg_extract_upper_mean(x, m, "B")
  expect_equal(out$cell_id, c(3L, 9L))
  expect_equal(out$threshold, c(8, 4.75))
  expect_equal(out$upper_mean, c(8, 10))
  expect_equal(out$n_upper, c(3L, 1L))
  expect_equal(sg_extract_upper_mean(x, m, 2, 0)$upper_mean, c(8, 4))
  expect_equal(sg_extract_upper_mean(x, m, 2, 1), transform(out, threshold = c(8, 10)),
               ignore_attr = TRUE)
  expect_equal(out$threshold, sg_extract_features(x, m, "intensity", "B")$B_q75)
  x$metadata$hsi_valid <- array(TRUE, dim(x$pixels))
  x$metadata$hsi_valid[2, 2, 2] <- NA
  expect_equal(sg_extract_upper_mean(x, m, "B")$upper_mean, c(8, 3))
})

test_that("empty masks, missing signal and mismatched frames are explicit", {
  x <- new_sg_image(matrix(c(NA_real_, Inf, 4, 5), 2))
  m <- new_sg_mask(matrix(c(1L, 1L, 3L, 0L), 2))
  out <- sg_extract_upper_mean(x, m)
  expect_equal(out$area, c(2L, 1L))
  expect_equal(out$n_valid, c(0L, 1L))
  expect_equal(out$n_upper, c(0L, 1L))
  expect_equal(out$upper_mean, c(NA_real_, 4))
  expect_equal(nrow(sg_extract_upper_mean(x, new_sg_mask(matrix(0, 2, 2)))), 0L)
  for (p in list(-1, Inf, 2, NA, c(0, 1))) expect_error(sg_extract_upper_mean(x, m, prob = p))
  for (k in list(0, 2, "absent", 1.2, c(1, 1))) expect_error(sg_extract_upper_mean(x, m, k))
  expect_error(sg_extract_upper_mean(x, new_sg_mask(matrix(1, 2, 1))), "frame")
  m$origin$x <- 1
  expect_error(sg_extract_upper_mean(x, m), "frame")
  m$origin$x <- 0
  m$image_id <- "other"
  expect_error(sg_extract_upper_mean(x, m), "frame")
})
