#' Train a cell instance model from reviewed annotations
#'
#' Collect reviewed image and mask pairs across annotation rounds. Prepare
#' tiles from the original intensities, train a single-channel StarDist model
#' and send editable predictions to Masque or [sg_app()] for the next review.
#'
#' @param pairs A list returned by `sg_hitl_add()`. Start with `list()`.
#' @param image An original `sg_image`. For a Masque return, use its `image`.
#' @param mask A non-empty instance mask reviewed in R. Inspect the overlay
#'   before [sg_review_mask()]. A device review alone does not qualify.
#' @param subject_id Pseudonymous subject identifier. Keep it the same for
#'   every field, crop, time point and slide from that subject.
#' @param split Exactly `"train"`, `"validation"` or `"test"`. Assign whole
#'   subjects before reviewing. Keep test subjects separate across rounds.
#' @param channel One-based index of the input channel. Its name must be
#'   unique and consistent across images. For a model proposal select the
#'   channel used for prediction. Channel order may vary. In
#'   `sg_hitl_propose()`, `NULL` uses the recorded name for a fitted model
#'   or the first channel for a pretrained model.
#' @param expected_revision Current annotation revision of the collected
#'   pair, recorded before editing. A stale revision prevents replacement.
#' @param tile_size Edge length in pixels, a multiple of 16. Incomplete
#'   border tiles and tiles without objects are excluded.
#' @param destination Optional new directory for the training dataset.
#' @param save_path Parent directory for the new `stardist_model` directory.
#'   Use a fresh directory for each round.
#' @param n_epochs,steps_per_epoch,seed Passed to [sg_train_stardist()].
#' @param base_model Use `NULL` for a new network or `"2D_versatile_fluo"`
#'   to fine-tune the pretrained StarDist model for fluorescent nuclei.
#' @param model An `sg_trained_model` from `sg_hitl_train()`, the path to
#'   its trusted [sg_package_model()] archive or `"2D_versatile_fluo"` for
#'   the first editable proposal. StarDist may download pretrained weights
#'   on first use.
#' @param path Optional new `.masque` file for the proposed mask.
#' @param name Non-identifying display name for Masque.
#'
#' @details
#' The collection retains the full images, review records and annotations.
#' Save it locally with `saveRDS()` and reopen it in a trusted R session.
#' Changes after collection invalidate the pair. Subject assignments remain
#' fixed when more fields are added. Use pseudonymous image and group IDs
#' because they also occur in dataset manifests and packaged models.
#' To correct an existing field, review its replacement and call
#' `sg_hitl_replace()` with the original image. The subject, split,
#' channel and position stay fixed. The pair records prior revision IDs.
#' Keep earlier collections to retain the previous pixel masks.
#'
#' Each round starts from the specified base and uses all included training
#' tiles. For an independent test, annotate the test fields without model
#' suggestions and verify that no pretrained model used them for fitting.
#' At least one separate validation subject is required. Test tiles are
#' reserved for independent assessment with [sg_evaluate_segmentation()].
#' The trainer uses per-tile percentiles. Proposals use the same percentile
#' levels over the whole selected plane and the recorded detection thresholds.
#' Save the proposed mask together with its original image for
#' [sg_import_masque()]. A prediction is always staged for review.
#'
#' @return `sg_hitl_add()` and `sg_hitl_replace()` return an updated list of pairs.
#'   `sg_hitl_prepare()`
#'   returns an `sg_training_set`. `sg_hitl_train()` returns an `sg_trained_model`.
#'   `sg_hitl_propose()` returns a staged `sg_mask` for the input image.
#' @seealso [sg_export_masque()], [sg_mask_status()], [sg_prepare_training_data()]
#' @export
#' @examples
#' # Two synthetic fields with known instance labels.
#' pairs <- list()
#' for (i in 1:2) {
#'   x <- matrix(seq_len(64 * 64) / 4096, 64, 64)
#'   labels <- (row(x) - 30)^2 + (col(x) - 20 * i)^2 < 64
#'   image <- new_sg_image(x + labels, id = paste0("field-", i))
#'   mask <- new_sg_mask(labels * 1L, image_id = image$id, status = "reviewed")
#'   pairs <- sg_hitl_add(pairs, image, mask, paste0("S", i),
#'                        c("train", "validation")[i])
#' }
#' dataset <- sg_hitl_prepare(pairs)
#' dataset$manifest$split$tile_counts
#' \dontrun{
#' # Requires StarDist and TensorFlow. next_image is an unseen sg_image.
#' fit <- sg_hitl_train(pairs, save_path = "round-01")
#' proposed <- sg_hitl_propose(fit, next_image, path = "next.masque")
#' returned <- sg_import_masque("edited.masque", next_image, proposed)
#' sg_plot_overlay(returned$image, returned$mask)
#' }
sg_hitl_add <- function(pairs, image, mask, subject_id, split, channel = 1L) {
  .sg_assert_image(image)
  .sg_assert_mask(mask)
  if (missing(subject_id) || !.sg_masque_string(subject_id) ||
      missing(split) || !.sg_masque_string(split) || !split %in% .sg_splits) {
    .sg_abort("Provide a subject ID and choose train, validation or test.")
  }
  status <- sg_mask_status(mask)
  if (!identical(status$status, "reviewed") || !isTRUE(status$consistent)) {
    .sg_abort("Review the current mask in R before adding it.",
              class = "sg_conflict_error", code = "REVISION_CONFLICT")
  }
  if (!identical(mask$mask_type, "instance") || !isTRUE(any(mask$labels > 0L))) {
    .sg_abort("Provide a non-empty instance mask.", code = "NOT_INSTANCE_MASK")
  }
  if (!identical(dim(image$pixels)[1:2], dim(mask$labels)) ||
      !identical(image$plane, mask$plane) || !identical(image$origin, mask$origin) ||
      (!is.null(mask$image_id) && !identical(.sg_image_id(image), mask$image_id))) {
    .sg_abort("The reviewed mask does not belong to this field.",
              code = "DIMENSION_MISMATCH")
  }
  .sg_check_mask_source(image, mask)
  valid <- mask$provenance$hsi_valid
  if (!is.null(valid) && (!is.logical(valid) ||
      !identical(dim(valid), dim(mask$labels)) || !isTRUE(all(valid)))) {
    .sg_abort("The mask includes unsupported pixels.")
  }
  ids <- .sg_masque_ids(mask$labels)
  legend <- sg_mask_legend(mask)
  if (!identical(sort(legend$label), ids) || anyNA(legend$object_id) ||
      any(!nzchar(trimws(legend$object_id))) || anyDuplicated(legend$object_id)) {
    .sg_abort("Every instance needs one unique object ID.", code = "LEGEND_INCOMPLETE")
  }
  channel <- .sg_whole(channel)
  selected <- .sg_hitl_channel(image, channel)
  target <- mask$provenance$hitl$channel
  if (!is.null(target) && !identical(unname(selected$channels), target)) {
    .sg_abort("Select the input channel used for this model proposal.",
              class = "sg_conflict_error", code = "REVISION_CONFLICT")
  }
  pair <- list(image = image, mask = mask, subject_id = trimws(subject_id),
               split = unname(split), channel = channel,
               annotation_revision = status$revision,
               input_digest = .sg_array_digest(selected$pixels))
  pair$receipt <- .sg_hitl_receipt(pair)
  if (!is.list(pairs) || is.data.frame(pairs)) .sg_abort("Expected a list of pairs.")
  result <- c(pairs, list(pair))
  .sg_hitl_validate(result)
  result
}

#' @rdname sg_hitl_add
#' @export
sg_hitl_replace <- function(pairs, image, mask, expected_revision) {
  .sg_hitl_validate(pairs)
  .sg_assert_image(image)
  key <- .sg_masque_image_key(image)
  i <- which(vapply(pairs, function(p) {
    identical(.sg_masque_image_key(p$image), key)
  }, logical(1)))
  if (length(i) != 1L || missing(expected_revision) ||
      !identical(pairs[[i]]$annotation_revision, expected_revision)) {
    .sg_abort("The original field or its collected revision has changed.",
              class = "sg_conflict_error", code = "REVISION_CONFLICT")
  }
  old <- pairs[[i]]
  updated <- sg_hitl_add(list(), old$image, mask, old$subject_id, old$split,
                         old$channel)[[1L]]
  if (identical(updated$annotation_revision, expected_revision)) return(pairs)
  updated$previous_revisions <- c(old$previous_revisions, expected_revision)
  updated$receipt <- .sg_hitl_receipt(updated)
  pairs[[i]] <- updated
  pairs
}

.sg_hitl_channel <- function(image, channel) {
  selected <- sg_select_channel(image, channel = channel)
  sx <- image$resolution$x_um %||% NA_real_
  sy <- image$resolution$y_um %||% NA_real_
  scale <- c(sx, sy)
  missing_scale <- all(is.na(scale) & !is.nan(scale))
  if (length(sx) != 1L || length(sy) != 1L ||
      !(missing_scale || (is.numeric(scale) && all(is.finite(scale) & scale > 0)))) {
    .sg_abort("Provide both positive pixel sizes or leave both unknown.")
  }
  if (length(image$channels) != (if (is.matrix(image$pixels)) 1L else dim(image$pixels)[3]) ||
      !.sg_masque_string(selected$channels) ||
      sum(image$channels %in% selected$channels) != 1L) {
    .sg_abort("Select one uniquely named channel.")
  }
  if (!all(is.finite(selected$pixels)) || !isTRUE(all(.sg_support(selected)))) {
    .sg_abort("Training and prediction require fully supported finite intensities.")
  }
  # The selected intensities and the annotation share the original field.
  selected$plane <- image$plane
  selected$id <- .sg_image_id(image)
  selected
}

.sg_hitl_receipt <- function(pair) {
  pair$receipt <- NULL
  digest::digest(pair, algo = "sha256", serializeVersion = 2L)
}

.sg_hitl_validate <- function(pairs) {
  if (!is.list(pairs) || is.data.frame(pairs)) .sg_abort("Expected a list of pairs.")
  if (!length(pairs)) return(invisible(TRUE))
  for (p in pairs) {
    if (!is.list(p) || !inherits(p$image, "sg_image") ||
        !inherits(p$mask, "sg_mask") || !identical(p$receipt, .sg_hitl_receipt(p))) {
      .sg_abort("A pair has changed or was not collected with {.fn sg_hitl_add}.",
                class = "sg_conflict_error", code = "REVISION_CONFLICT")
    }
  }
  values <- function(f) vapply(pairs, f, character(1), USE.NAMES = FALSE)
  splits <- values(function(p) p$split)
  check_origin <- function(keys) {
    use <- !is.na(keys) & nzchar(keys)
    if (any(splits[use] != splits[match(keys[use], keys)])) {
      .sg_abort("One subject or image source appears in different splits.",
                code = "SPLIT_LEAKAGE")
    }
  }
  check_origin(values(function(p) p$subject_id))
  check_origin(values(function(p) p$image$id %||% NA_character_))
  check_origin(values(function(p) p$image$source_digest %||% NA_character_))
  if (anyDuplicated(values(function(p) p$input_digest))) {
    .sg_abort("This channel image has already been collected.", code = "SPLIT_LEAKAGE")
  }
  if (length(unique(values(function(p) p$image$channels[p$channel]))) != 1L) {
    .sg_abort("Use the same named input channel for every field.")
  }
  spectral_band <- function(p) {
    b <- p$image$bands
    if (is.null(b)) return(NULL)
    band <- .sg_band_descriptor(b, p$channel)
    band$c <- NULL  # Channel order can change between fields.
    band
  }
  first <- pairs[[1L]]
  band <- spectral_band(first)
  for (p in pairs) {
    if (!identical(spectral_band(p), band) ||
        !identical(p$image$value_semantics, first$image$value_semantics) ||
        !isTRUE(all.equal(.sg_pixel_size(p$image), .sg_pixel_size(first$image),
                          tolerance = 1e-9))) {
      .sg_abort("The selected band, pixel scale and value semantics must agree.")
    }
  }
  invisible(TRUE)
}

#' @rdname sg_hitl_add
#' @export
sg_hitl_prepare <- function(pairs, tile_size = 64L, destination = NULL) {
  .sg_hitl_validate(pairs)
  tile_size <- .sg_whole(tile_size)
  if (length(tile_size) != 1L || tile_size %% 16L != 0L) {
    .sg_abort("StarDist needs a tile size that is a multiple of 16.")
  }
  subjects <- vapply(pairs, function(p) p$subject_id, "")
  splits <- vapply(pairs, function(p) p$split, "")
  if (!all(c("train", "validation") %in% splits)) {
    .sg_abort("Collect at least one training and one independent validation subject.")
  }
  # A larger crop can contain a training tile copied into another split
  # even when the fields have different image IDs and different extents.
  seen <- new.env(parent = emptyenv())
  projected <- lapply(pairs, function(p) {
    pixels <- .sg_hitl_channel(p$image, p$channel)
    grid <- .sg_tile_grid(dim(p$mask$labels), tile_size, 0L, "exclude")
    included <- FALSE
    for (i in which(!grid$partial)) {
      rr <- grid$row[i] - 1L + seq_len(tile_size)
      cc <- grid$col[i] - 1L + seq_len(tile_size)
      if (!any(p$mask$labels[rr, cc] > 0L)) next
      included <- TRUE
      key <- .sg_array_digest(pixels$pixels[rr, cc, drop = FALSE])
      if (!is.null(seen[[key]]) && !identical(seen[[key]], p$split)) {
        .sg_abort("An identical tile appears in two splits.", code = "SPLIT_LEAKAGE")
      }
      seen[[key]] <- p$split
    }
    if (!included) {
      .sg_abort("Each field needs at least one complete tile containing an object.")
    }
    list(image = pixels, mask = p$mask, subject_id = p$subject_id,
         annotation_revision = p$annotation_revision)
  })
  first <- !duplicated(subjects)
  sg_prepare_training_data(
    projected, destination = destination, tile_size = tile_size,
    group_splits = stats::setNames(splits[first], subjects[first]),
    require_reviewed = TRUE, backend = "stardist",
    normalization = list(method = "percentile", low = 1, high = 99.8)
  )
}

#' @rdname sg_hitl_add
#' @export
sg_hitl_train <- function(pairs, save_path, tile_size = 64L, n_epochs = 100L,
                           steps_per_epoch = 100L, seed = 1L, base_model = NULL) {
  if (missing(save_path) || !.sg_masque_string(save_path)) {
    .sg_abort("Choose a directory for this training round.")
  }
  if (!is.null(base_model) && !identical(base_model, "2D_versatile_fluo")) {
    .sg_abort("Choose NULL or the single-channel 2D_versatile_fluo base model.")
  }
  dataset <- sg_hitl_prepare(pairs, tile_size = tile_size)
  fit <- sg_train_stardist(
    dataset, save_path = save_path, n_epochs = n_epochs, base_model = base_model,
    steps_per_epoch = steps_per_epoch, seed = seed, require_validation = TRUE
  )
  # Keep the effective settings with the weights, including the case where
  # the backend could not optimise detection thresholds on validation tiles.
  thresholds <- fit$model_card$evaluation
  if (is.null(thresholds$prob) || is.null(thresholds$nms)) {
    cli::cli_warn("Validation thresholds unavailable. Using StarDist defaults.")
    thresholds <- list(prob = 0.5, nms = 0.4)
  }
  fit$model_card$hitl <- list(
    dataset_digest = dataset$manifest$dataset_digest,
    base_model = fit$base_model,
    channel = unname(pairs[[1L]]$image$channels[pairs[[1L]]$channel]),
    prob = thresholds$prob, nms = thresholds$nms
  )
  fit
}

#' @rdname sg_hitl_add
#' @export
sg_hitl_propose <- function(model, image, path = NULL, name = "Cell proposal",
                            channel = NULL) {
  .sg_assert_image(image)
  if (!is.null(path)) {
    .sg_masque_require()
    .sg_masque_dimensions(ncol(image$pixels), nrow(image$pixels))
    if (!.sg_masque_string(path) || !.sg_masque_name(name) || file.exists(path)) {
      .sg_abort("Choose a new Masque file and a valid display name.")
    }
  }
  if (identical(model, "2D_versatile_fluo")) {
    channel <- .sg_whole(channel %||% 1L)
    selected <- .sg_hitl_channel(image, channel)
    settings <- list(channel = unname(selected$channels), base_model = model)
    mask <- sg_protocol_run(image, "stardist.2d.v1", model = model, channel = channel)
  } else {
    if (.sg_masque_string(model)) model <- sg_load_model(model, allow_legacy = FALSE)
    index <- .sg_hitl_model_channel(model, image)
    if (!is.null(channel) && !identical(.sg_whole(channel), index)) {
      .sg_abort("The chosen channel differs from the model input.")
    }
    channel <- index
    settings <- model$model_card$hitl
    norm <- model$model_card$normalization
    mask <- sg_predict_model(
      model, image, channel = channel, prob_thresh = settings$prob,
      nms_thresh = settings$nms, normalize_low = norm$low, normalize_high = norm$high
    )
  }
  # Retain the exact source frame for the tablet round trip.
  mask$plane <- image$plane
  mask$provenance$hitl <- list(
    source_image = .sg_masque_image_key(image), channel = settings$channel,
    dataset_digest = settings$dataset_digest, base_model = settings$base_model
  )
  if (!.sg_check_labels(mask$labels, connectivity = 4L)$ok) {
    mask <- sg_cleanup_labels(mask, disconnected = "split", relabel = "none")
  }
  if (!is.null(path)) sg_export_masque(image, mask, path, name, channels = channel)
  mask
}

.sg_hitl_model_channel <- function(model, image) {
  if (!inherits(model, "sg_trained_model") || !identical(model$backend, "stardist") ||
      is.null(model$model_card$hitl) || is.null(model$dataset_manifest)) {
    .sg_abort("Use a StarDist model from {.fn sg_hitl_train}.")
  }
  settings <- model$model_card$hitl
  manifest <- model$dataset_manifest
  sg_validate_training_manifest(manifest, mask_type = "instance")
  norm <- model$model_card$normalization
  expected <- model$model_card$evaluation
  if (is.null(expected$prob) || is.null(expected$nms)) {
    expected <- list(prob = 0.5, nms = 0.4)
  }
  same_number <- function(a, b) {
    is.numeric(a) && length(a) == 1L && is.finite(a) &&
      is.numeric(b) && length(b) == 1L && isTRUE(a == b)
  }
  if (!is.list(settings) ||
      !identical(settings$dataset_digest, manifest$dataset_digest) ||
      !identical(settings$channel, unname(unlist(manifest$channels))) ||
      !same_number(settings$prob, expected$prob) ||
      !same_number(settings$nms, expected$nms) ||
      !is.list(norm) || !same_number(norm$low, manifest$normalization$low) ||
      !same_number(norm$high, manifest$normalization$high)) {
    .sg_abort("Model and training manifest disagree.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  channel <- unname(which(image$channels == settings$channel))
  if (length(channel) != 1L) .sg_abort("The model channel is missing or ambiguous.")
  selected <- .sg_hitl_channel(image, channel)
  px <- .sg_pixel_size(selected)
  compatible <- function(a, b) isTRUE(all.equal(a, b, tolerance = 1e-9))
  if (!identical(.sg_as_json_value(.sg_image_descriptor(selected)$bands), manifest$bands) ||
      !identical(selected$value_semantics, manifest$value_semantics) ||
      !compatible(px$x, manifest$pixel_size$x) ||
      !compatible(px$y, manifest$pixel_size$y)) {
    .sg_abort("Match the training band, pixel scale and value semantics.")
  }
  channel
}
