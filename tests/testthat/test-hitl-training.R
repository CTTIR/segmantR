test_that("a round uses reviewed training and validation tiles and stages its output", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  local_mocked_bindings(
    sg_train_stardist = function(training_data, save_path, require_validation, ...) {
      expect_true(require_validation)
      fit <- .sg_training_tiles(training_data, c("train", "validation"))
      expect_identical(vapply(fit, function(t) t$split, ""), c("train", "validation"))
      new_sg_trained_model(
        save_path, "stardist", "none", list(), dataset_manifest = training_data$manifest,
        model_card = list(normalization = list(low = 1, high = 99.8),
                          evaluation = list(prob = 0.235, nms = 0.32))
      )
    },
    sg_predict_model = function(model, image, channel, prob_thresh, nms_thresh,
                                normalize_low, normalize_high) {
      expect_identical(channel, 1L)
      expect_equal(c(prob_thresh, nms_thresh), c(0.235, 0.32))
      expect_equal(c(normalize_low, normalize_high), c(1, 99.8))
      labels <- matrix(0L, 32, 32)
      labels[c(2, 32 * 32)] <- 1L
      sg_stage_mask(new_sg_mask(labels, image_id = image$id,
        provenance = list(model_digest = "example")))
    }
  )
  pairs <- list()
  for (i in 1:3) {
    pixels <- matrix(seq_len(32 * 32) + i, 32, 32)
    img <- new_sg_image(array(c(pixels * 2, pixels), c(32L, 32L, 2L)),
                        channels = c("Other", "Target"), id = paste0("f", i))
    labels <- matrix(0L, 32, 32)
    labels[3:12, 4:11] <- 1L
    mask <- new_sg_mask(labels, image_id = img$id, status = "reviewed")
    pairs <- sg_hitl_add(pairs, img, mask, paste0("s", i),
                          c("train", "validation", "test")[i], 2L)
  }
  fit <- sg_hitl_train(pairs, withr::local_tempdir(), tile_size = 32L)
  new <- new_sg_image(pixels + 12, channels = "Target", id = "unseen", plane = list(c = 0L))
  path <- withr::local_tempfile(fileext = ".masque")
  proposal <- sg_hitl_propose(fit, new, path)
  expect_error(sg_hitl_propose(fit, new, channel = 2L), class = "sg_error")
  expect_identical(proposal$plane, new$plane)
  expect_equal(proposal$n_cells, 2L)
  expect_identical(sg_mask_status(proposal)$status, "staged")
  back <- sg_import_masque(path, new, proposal)
  expect_identical(back$mask$provenance$model_digest, "example")
  expect_identical(back$mask$labels, proposal$labels)
  expect_false(back$reviewed_on_device)
  expect_error(sg_hitl_propose(fit, new, path), class = "sg_error")
  expect_error(sg_hitl_add(pairs, new, back$mask, "s4", "train"),
               class = "sg_conflict_error")
  changed <- new
  changed$resolution <- list(x_um = 0.5, y_um = 0.5)
  expect_error(sg_hitl_propose(fit, changed), class = "sg_error")
  changed <- new
  changed$channels <- "Other"
  expect_error(sg_hitl_propose(fit, changed), class = "sg_error")
  altered <- fit
  altered$model_card$normalization$high <- 40
  expect_error(sg_hitl_propose(altered, new), class = "sg_integrity_error")
  altered <- fit
  altered$model_card$hitl$prob <- 0.8
  expect_error(sg_hitl_propose(altered, new), class = "sg_integrity_error")
  altered <- fit
  altered$dataset_manifest$value_semantics <- "raw"
  expect_error(sg_hitl_propose(altered, new), class = "sg_integrity_error")
  fit$model_card$hitl$dataset_digest <- "other"
  expect_error(sg_hitl_propose(fit, new), class = "sg_integrity_error")
})

test_that("fixed assignments and strict review reject conflicting metadata", {
  image <- new_sg_image(matrix(seq_len(32 * 32), 32L))
  mask <- new_sg_mask(matrix(1L, 32L, 32L), status = "reviewed")
  pair <- list(image = image, mask = mask, subject_id = "A")
  expect_error(sg_dataset_manifest(list(pair), group_splits = c(B = "train")),
               class = "sg_error")
  expect_error(sg_dataset_manifest(list(pair), group_splits = c(A = "train"),
                                   split = c(train = 1, validation = 0, test = 0)),
               class = "sg_error")
  pair$mask$labels[1, 1] <- 0L
  expect_error(sg_dataset_manifest(list(pair), group_splits = c(A = "train"),
                                   require_reviewed = TRUE), class = "sg_conflict_error")
})

test_that("a local StarDist round can return to Masque without auto-approval", {
  skip_if_not(identical(Sys.getenv("SEGMANTR_TEST_STARDIST_TRAINING"), "true"),
              "requires an explicitly enabled StarDist training environment")
  skip_if_not_installed("reticulate")
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  skip_if_not(.sg_python_selected(), "requires a selected Python")
  withr::local_seed(245)
  pairs <- list()
  for (i in seq_len(6)) {
    key <- paste0("s", i)
    px <- matrix(rnorm(64 * 64, 15, 2), 64L)
    labels <- matrix(0L, 64L, 64L)
    labels[(row(px) - 18 - i)^2 + (col(px) - 18)^2 <= 64] <- 301L
    labels[(row(px) - 45)^2 + (col(px) - 40 - i)^2 <= 81] <- 90000L
    px[labels > 0] <- px[labels > 0] + 30
    image <- new_sg_image(px, channels = "Nuclei", id = key)
    mask <- new_sg_mask(labels, image_id = key, status = "reviewed")
    part <- c(rep("train", 4), "validation", "test")[i]
    pairs <- sg_hitl_add(pairs, image, mask, key, part)
  }
  directory <- withr::local_tempdir()
  fit <- sg_hitl_train(pairs, directory, n_epochs = 1L, steps_per_epoch = 1L)
  expect_equal(fit$training_metrics$n_training_tiles, 4)
  expect_equal(fit$training_metrics$n_validation_tiles, 1)
  expect_true(all(is.finite(fit$training_metrics$loss)))
  file <- file.path(directory, "round.segmantR")
  sg_package_model(fit, file)
  next_field <- new_sg_image(px + 1, channels = "Nuclei", id = "unseen")
  path <- file.path(directory, "prediction.masque")
  proposal <- sg_hitl_propose(file, next_field, path)
  expect_identical(sg_mask_status(proposal)$status, "staged")
  back <- sg_import_masque(path, next_field, proposal)
  expect_identical(back$mask$labels, proposal$labels)
  expect_false(back$reviewed_on_device)
  expect_identical(back$mask$provenance$hitl$dataset_digest,
                   fit$dataset_manifest$dataset_digest)
})

test_that("a first fluorescence proposal is tied to the selected signal", {
  local_mocked_bindings(
    sg_protocol_run = function(image, protocol, model, channel) {
      expect_identical(protocol, "stardist.2d.v1")
      expect_identical(model, "2D_versatile_fluo")
      expect_identical(channel, 2L)
      sg_stage_mask(new_sg_mask(matrix(1L, 16, 16), image_id = image$id))
    }
  )
  img <- new_sg_image(array(seq_len(512), c(16L, 16L, 2L)), id = "unseen",
                      channels = c("Context", "Nuclei"), plane = list(c = 1L))
  proposal <- sg_hitl_propose("2D_versatile_fluo", img, channel = 2L)
  expect_identical(sg_mask_status(proposal)$status, "staged")
  expect_identical(proposal$plane, img$plane)
  expect_identical(proposal$provenance$hitl$channel, "Nuclei")
  expect_identical(proposal$provenance$hitl$base_model, "2D_versatile_fluo")
  wrong <- img
  wrong$pixels[1] <- 99L
  expect_error(sg_plot_overlay(wrong, proposal), class = "sg_conflict_error")
  expect_error(.sg_canvas_binding(wrong, proposal), class = "sg_conflict_error")
  expect_error(sg_hitl_propose("2D_versatile_fluo", img, channel = 1.5), class = "sg_error")
  expect_error(sg_hitl_train(list(), tempdir(), base_model = "2D_versatile_he"),
               class = "sg_error")
})
