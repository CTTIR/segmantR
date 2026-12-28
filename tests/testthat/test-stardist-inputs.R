test_that("StarDist validates numerical controls before consulting Python", {
  local_mocked_bindings(.sg_backend_status = function(...) fail("reached Python"))
  for (x in list(0, -1, 2, 5.2, Inf, NA, c(8, 8), matrix(8))) {
    expect_error(sg_train_stardist(NULL, n_rays = x), "n_rays")
  }
  for (x in list(0.5, -1, 2^31, NA_real_, Inf, matrix(1))) {
    expect_error(sg_train_stardist(NULL, seed = x), "seed")
  }
  for (x in list(2, c(1L, 3L), c(-1, 0), c(1, NA), matrix(c(1, 2)))) {
    expect_error(sg_train_stardist(NULL, grid = x), "grid")
  }
  for (x in list(-1, c(-1, 99), c(99, 101), c(10, 10), c(1, NA), c(1, Inf))) {
    expect_error(sg_train_stardist(NULL, normalize = x), "normalize")
  }
})

test_that("StarDist radial targets use dense uint16-safe labels without changing originals", {
  labels <- matrix(c(0L, 1L, 65536L, 65537L, 2147483647L, 65536L), 2L)
  before <- labels
  expect_identical(.sg_stardist_labels(labels), matrix(c(0L, 1L, 2L, 3L, 4L, 2L), 2L))
  expect_identical(labels, before)
  expect_error(.sg_stardist_labels(matrix(seq_len(65536L), 256L)), "65,535")
})

test_that("training and prediction use the same normalisation on flat and sparse channels", {
  expect_equal(.sg_stardist_normalize(matrix(70L, 4, 4), c(1, 99.8)),
               matrix(0, 4, 4))
  ch <- matrix(255L, 64L, 64L)
  ch[1, 1] <- 4095L
  expect_equal(.sg_stardist_normalize(ch, c(1, 99.8)), (ch - 255) / 3840)
  ch[3, 5] <- NA
  expect_error(.sg_stardist_normalize(ch, c(0, 100)), "finite")
})

test_that("StarDist predictions honour saved percentiles and thresholds unless overridden", {
  source <- withr::local_tempdir()
  writeLines("config", file.path(source, "config.json"))
  mdl <- new_sg_trained_model(
    source, "stardist", "none", list(),
    model_card = list(normalization = list(method = "percentile", low = 2, high = 97),
                      evaluation = list(prob = 0.3, nms = 0.2)))
  image <- new_sg_image(matrix(seq_len(32L^2), 32L))
  local_mocked_bindings(
    .check_stardist = function() invisible(TRUE),
    .sg_stardist_predict = function(ch, ...) {
      expect_equal(ch, .sg_stardist_normalize(image$pixels, c(2, 97)))
      new_sg_mask(matrix(0L, nrow(ch), ncol(ch)))
    }
  )
  archive <- withr::local_tempfile(fileext = ".segmantR")
  sg_package_model(mdl, archive)
  for (model in list(mdl, archive)) {
    run <- sg_predict_model(model, image, output = "run")
    expect_equal(run$record$parameters$prob_thresh, 0.3)
    expect_equal(run$record$parameters$nms_thresh, 0.2)
    run <- sg_predict_model(model, image, prob_thresh = 0.65, output = "run")
    expect_equal(run$record$parameters$prob_thresh, 0.65)
  }
})
