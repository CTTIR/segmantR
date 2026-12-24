test_that("a local StarDist fit retains thresholds and predictions in its archive", {
  skip_if_not(identical(Sys.getenv("SEGMANTR_TEST_STARDIST_TRAINING"), "true"),
              "requires an explicitly enabled StarDist training environment")
  skip_if_not_installed("reticulate")
  skip_if_not(segmantR:::.sg_python_selected(), "requires a selected Python")
  withr::local_seed(20261224)
  frames <- lapply(1:6, function(i) {
    id <- paste0("frame-", i)
    px <- matrix(rnorm(64 * 64, 25, 2), 64, 64)
    yy <- row(px)
    xx <- col(px)
    mask <- matrix(0L, 64, 64)
    mask[(yy - 16 - i)^2 + (xx - 17)^2 <= 9^2] <- 1L
    mask[(yy - 44)^2 + (xx - 43 - i)^2 <= 10^2] <- 2L
    px[mask > 0] <- px[mask > 0] + 45
    list(image = new_sg_image(px, id = id, channels = "grayscale"),
         mask = new_sg_mask(mask, image_id = id, status = "reviewed"),
         subject_id = id)
  })
  dataset <- sg_prepare_training_data(
    frames, tile_size = 64L, split = c(train = 4, validation = 1, test = 1),
    require_reviewed = TRUE
  )
  work <- withr::local_tempdir()
  fit <- sg_train_stardist(
    dataset, n_epochs = 1L, steps_per_epoch = 1L, n_rays = 16L,
    seed = 12L, save_path = work, model_card = list(evaluation_split = "test")
  )
  expect_equal(fit$training_metrics$n_training_tiles, 4L)
  expect_equal(fit$training_metrics$n_validation_tiles, 1L)
  expect_identical(fit$model_card$evaluation_split, "validation")
  thresholds <- fit$model_card$evaluation
  expect_setequal(names(thresholds), c("prob", "nms"))
  expect_true(all(is.finite(unlist(thresholds))))
  archive <- file.path(work, "example.segmantR")
  sg_package_model(fit, archive)
  restored <- sg_load_model(archive, allow_legacy = FALSE)
  expect_identical(restored$integrity, "verified")
  expect_equal(restored$card$evaluation$metrics$prob, thresholds$prob)
  expect_equal(restored$card$evaluation$metrics$nms, thresholds$nms)
  expect_identical(restored$card$evaluation$split, "validation")
  part <- vapply(dataset$manifest$sources, function(x) x$split, "")
  image <- frames[[which(part == "validation")]]$image
  original <- sg_predict_model(fit, image)
  actual <- sg_predict_model(restored, image)
  expect_identical(actual$labels, original$labels)
  expect_identical(dim(actual$labels), c(64L, 64L))
  expect_identical(actual$image_id, image$id)
})
