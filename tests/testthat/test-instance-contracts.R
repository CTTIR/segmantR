contract_pairs <- function() {
  lapply(seq_len(3L), function(i) {
    id <- paste0("frame-", i)
    px <- array(seq_len(16L * 16L) + i, dim = c(16L, 16L, 1L))
    m <- matrix(0L, 16L, 16L)
    m[3:7, 3:6] <- 5L
    m[9:12, 9:13] <- 80001L
    list(image = new_sg_image(px, id = id),
         mask = new_sg_mask(m, image_id = id),
         subject_id = id)
  })
}

test_that("StarDist requires validation before using Python or creating output", {
  output <- file.path(withr::local_tempdir(), "models")
  ts <- sg_prepare_training_data(contract_pairs(), tile_size = 16L,
                                 split = c(train = 1, validation = 0, test = 0))
  local_mocked_bindings(.sg_backend_status = function(...) stop("reached backend"))
  expect_error(sg_train_stardist(ts, save_path = output), "validation split")
  for (bad in list(NA, 0, c(TRUE, TRUE), NULL, "yes", matrix(FALSE))) {
    expect_error(sg_train_stardist(ts, require_validation = bad), "require_validation")
  }
  expect_warning(expect_error(
    sg_train_stardist(ts, require_validation = FALSE, save_path = output),
    "reached backend"
  ), "reused")
  expect_false(dir.exists(output))
})

test_that("a missing or altered training tile cannot silently change the fit", {
  ts <- sg_prepare_training_data(contract_pairs(), tile_size = 16L,
                                 split = c(train = 1, validation = 1, test = 1))
  ids <- vapply(ts$manifest$tiles, function(t) t$tile_id, "")
  roles <- vapply(ts$manifest$tiles, function(t) t$split, "")
  key <- ids[roles == "validation"]
  missing <- ts
  missing$tiles[[key]] <- NULL
  expect_error(sg_train_stardist(missing), "Missing or reassigned")
  moved <- ts
  moved$tiles[[key]]$split <- "train"
  expect_error(sg_train_stardist(moved), "Missing or reassigned")
  changed <- ts
  changed$tiles[[key]]$image[1] <- 999L
  expect_error(sg_train_stardist(changed), class = "sg_integrity_error")
  changed <- ts
  changed$tiles[[key]]$labels[1] <- 8L
  expect_error(sg_train_stardist(changed), class = "sg_integrity_error")
  ts$tiles[[ids[roles == "test"]]] <- NULL
  local_mocked_bindings(.sg_backend_status = function(...) stop("reached backend"))
  expect_error(sg_train_stardist(ts), "reached backend")
})

test_that("training reads fitting tiles only and a full inspection verifies every tile", {
  path <- file.path(withr::local_tempdir(), "example")
  ts <- sg_prepare_training_data(contract_pairs(), path, tile_size = 16L,
                                 split = c(train = 1, validation = 1, test = 1))
  local_mocked_bindings(.sg_backend_status = function(...) stop("reached backend"))
  expect_error(sg_train_stardist(path), "reached backend")
  tiles <- ts$manifest$tiles
  roles <- vapply(tiles, function(t) t$split, "")
  withheld <- tiles[[which(roles == "test")]]
  writeBin(as.raw(1), file.path(path, withheld$mask_path))
  expect_error(sg_train_stardist(ts), "reached backend")
  expect_error(sg_validate_training_manifest(path), class = "sg_integrity_error")
  train <- tiles[[which(roles == "train")]]
  writeBin(as.raw(1), file.path(path, train$image_path))
  expect_error(sg_train_stardist(path), class = "sg_integrity_error")
})

test_that("dataset roles and frame bindings are verified", {
  pairs <- contract_pairs()
  create <- function(pairs) sg_dataset_manifest(
    pairs, tile_size = 16L, split = c(train = 1, validation = 1, test = 1)
  )
  man <- create(pairs)
  invalid <- man
  invalid$split$groups$validation <- I("wrong")
  expect_error(sg_validate_training_manifest(invalid), "group assignment")
  invalid <- man
  invalid$tiles[[2]]$tile_id <- man$tiles[[1]]$tile_id
  expect_error(sg_validate_training_manifest(invalid), "Duplicate tile")
  invalid <- man
  invalid$tiles[[2]]$source_index <- 88L
  expect_error(sg_validate_training_manifest(invalid), "invalid source")
  invalid <- pairs
  invalid[[1]]$mask$image_id <- "wrong"
  expect_error(create(invalid), "identity")
  invalid <- pairs
  invalid[[1]]$mask$origin$x <- 1
  expect_error(create(invalid), "origin")
  invalid <- pairs
  invalid[[1]]$mask$plane$t <- 1L
  expect_error(create(invalid), "plane")
})

test_that("evaluation distinguishes inclusive and strict IoU boundaries", {
  g <- new_sg_mask(matrix(c(80001L, 80001L, 0L, 0L), 2), image_id = "ref")
  p <- new_sg_mask(matrix(c(7L, 12L, 0L, 0L), 2), image_id = "ref")
  score <- suppressMessages(sg_evaluate_segmentation(p, g))
  expect_equal(attr(score, "detection"),
               list(reference = 1L, predicted = 2L, matched = 1L, missed = 0L,
                    false_positives = 1L, matched_strict = 0L))
  expect_equal(score$value[score$metric == "f1_detection"], 2 / 3)
  expect_equal(score$value[score$metric == "panoptic_quality"], 0)
  empty <- suppressMessages(sg_evaluate_segmentation(
    p, g, valid = matrix(c(FALSE, FALSE, TRUE, TRUE), 2)
  ))
  expect_true(all(empty$value == 1))
  expect_true(all(unlist(attr(empty, "detection")) == 0))
  g$origin$downsample <- 2
  expect_error(sg_evaluate_segmentation(p, g), "origins")
  g$origin <- p$origin
  g$image_id <- "other"
  expect_error(sg_evaluate_segmentation(p, g), "identities")
  g$image_id <- p$image_id
  g$plane$z <- 1L
  expect_error(sg_evaluate_segmentation(g, p), "planes")
})

test_that("upper mean accepts the content-bound mask of an anonymous image", {
  img <- sg_example_image("fluorescence_nuclei")
  expect_null(img$id)
  run <- suppressMessages(sg_protocol_run(img, "threshold.otsu.v1",
                                           min_area = 5L, output = "run"))
  mask <- run$mask
  expect_match(mask$image_id, "^sha256:")
  out <- sg_extract_upper_mean(img, mask)
  expect_equal(nrow(out), mask$n_cells)
  img$pixels[1] <- img$pixels[1] + 1
  expect_error(sg_extract_upper_mean(img, mask), "frame")
})

test_that("upper mean intersects image and mask support while retaining object IDs", {
  image <- new_sg_image(matrix(c(5, 6, 8, 20, 10, 12), 2L), id = "ref")
  image$metadata$hsi_valid <- matrix(c(TRUE, FALSE, TRUE, TRUE, FALSE, TRUE), 2L)
  mask <- new_sg_mask(matrix(c(2L, 2L, 2L, 2L, 8L, 8L), 2L), image_id = "ref")
  mask$provenance$hsi_valid <- matrix(c(TRUE, TRUE, TRUE, FALSE, TRUE, NA), 2L)
  res <- sg_extract_upper_mean(image, mask)
  expect_equal(res$cell_id, c(2L, 8L))
  expect_equal(res$area, c(4, 2))
  expect_equal(res$n_valid, c(2, 0))
  expect_equal(res$upper_mean, c(8, NA))
  mask$provenance$hsi_valid <- matrix(TRUE, 3L, 2L)
  expect_error(sg_extract_upper_mean(image, mask), "mask support")
})
