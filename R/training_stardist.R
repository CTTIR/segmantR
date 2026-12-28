# StarDist training and backend-agnostic prediction

#' Train a StarDist 2D model
#'
#' Trains a StarDist model on a prepared instance dataset. All data checks
#' run in R before Python is touched: the dataset must be an instance
#' dataset without split leakage, every training mask must be integer with
#' background 0 and one connected part per positive id, and the training
#' split must not be empty. Only then is the optional Python runtime
#' (`stardist`, `tensorflow`, `csbdeep` through reticulate) checked; when it
#' is missing an `sg_capability_error` with code `CAPABILITY_UNAVAILABLE`
#' and an installation hint is signalled.
#'
#' @param training_data An `sg_training_set` from
#'   [sg_prepare_training_data()] (in memory or on disk), or the path of a
#'   prepared dataset directory.
#' @param base_model Optional pretrained StarDist model name to fine-tune
#'   (e.g. `"2D_versatile_fluo"`); `NULL` trains from a new configuration.
#'   Fine-tuning copies its configuration and weights into a new model under
#'   `save_path`/`name`, preserving the pretrained architecture and cache.
#' @param n_epochs,steps_per_epoch Training length.
#' @param learning_rate Adam learning rate.
#' @param n_rays Number of radial directions (at least three) for a new model. Fine-tuning
#'   preserves the pretrained architecture.
#' @param grid Two positive powers of two for a new model's subsampling grid.
#' @param normalize Lower and upper percentiles from 0 to 100 for per-channel,
#'   per-tile normalisation. If the percentile limits coincide, use the
#'   observed range. Constant channels map to zero.
#' @param save_path Directory for the trained model (default: a temporary
#'   directory).
#' @param name Model name (one directory component below `save_path`).
#'   An existing model destination is rejected rather than overwritten.
#' @param model_card Model card fields (purpose, data_domain, limitations,
#'   license, ...), see [new_sg_trained_model()].
#' @param seed Non-negative integer seed for Python, NumPy and TensorFlow.
#' @param verbose Logical; print progress.
#' @param require_validation Require at least one included validation tile
#'   before starting Python. Defaults to `TRUE`. Set to `FALSE` only for
#'   training-only experiments. With no validation tiles this explicitly
#'   reuses the training data for monitoring and threshold selection. The
#'   model card then reports the evaluation split as `"train"`.
#'
#' @details The manifest is checked across all groups. Only training and
#'   validation tile payloads are read. Use [sg_validate_training_manifest()]
#'   on the prepared directory for a full integrity check including test data.
#' StarDist uses unsigned 16-bit instances to compute radial targets. For
#' this computation each tile is numbered consecutively from one, up to
#' 65,535 objects. Original labels and the manifest remain unchanged.
#' New models require complete tiles divisible by eight times the grid
#' along each axis. Recorded training settings take precedence over any
#' conflicting user-supplied model card fields.
#'
#' @return An `sg_trained_model` with backend `"stardist"`, the dataset
#'   manifest, runtime description and evaluation metrics (validation split
#'   thresholds when available). The model path contains saved configuration
#'   and weights, and the requested learning rate applies to both new models
#'   and fine-tuning.
#' @export
#' @examples
#' \donttest{
#' img <- sg_example_image("fluorescence_nuclei")
#' msk <- sg_cleanup_labels(sg_example_mask("fluorescence_nuclei"),
#'                          disconnected = "split")
#' ts <- sg_prepare_training_data(
#'   list(list(image = img, mask = msk, subject_id = "A"),
#'        list(image = img, mask = msk, subject_id = "B")),
#'   tile_size = 32L, split = c(train = 0.5, validation = 0.5, test = 0)
#' )
#' # Requires Python stardist; otherwise a classified capability error:
#' try(sg_train_stardist(ts, n_epochs = 1L))
#' }
sg_train_stardist <- function(training_data, base_model = NULL,
                              n_epochs = 100L, steps_per_epoch = 100L,
                              learning_rate = 3e-4, n_rays = 32L,
                              grid = c(2L, 2L), normalize = c(1, 99.8),
                              save_path = NULL, name = "stardist_model",
                              model_card = list(), seed = 1L,
                              verbose = TRUE, require_validation = TRUE) {
  if (!is.logical(require_validation) || length(require_validation) != 1L ||
      is.na(require_validation) || !is.null(dim(require_validation))) {
    .sg_abort("{.arg require_validation} must be TRUE or FALSE.")
  }
  destination <- .sg_stardist_training_destination(save_path, name)
  for (value in list(n_epochs = n_epochs, steps_per_epoch = steps_per_epoch)) {
    if (!is.numeric(value) || is.complex(value) || is.object(value) ||
        !is.null(dim(value)) || length(value) != 1L || !is.finite(value) ||
        value < 1 || value != floor(value) || value > .Machine$integer.max) {
      cli::cli_abort("StarDist training lengths must be positive whole numbers.")
    }
  }
  if (!is.numeric(learning_rate) || is.complex(learning_rate) ||
      is.object(learning_rate) || !is.null(dim(learning_rate)) ||
      length(learning_rate) != 1L || !is.finite(learning_rate) ||
      learning_rate <= 0) {
    cli::cli_abort("{.arg learning_rate} must be positive and finite.")
  }
  numeric_arg <- function(x, n) {
    is.numeric(x) && !is.complex(x) && !is.object(x) && is.null(dim(x)) &&
      length(x) == n && all(is.finite(x))
  }
  if (!numeric_arg(seed, 1L) || seed < 0 || seed > .Machine$integer.max ||
      seed != trunc(seed)) .sg_abort("Use a non-negative integer {.arg seed}.")
  if (!numeric_arg(n_rays, 1L) || n_rays < 3 || n_rays > .Machine$integer.max ||
      n_rays != trunc(n_rays)) .sg_abort("Use an integer {.arg n_rays} of at least three.")
  if (!numeric_arg(grid, 2L) || any(grid < 1 | grid > .Machine$integer.max) ||
      any(log2(grid) != floor(log2(grid)))) {
    .sg_abort("Both {.arg grid} values must be positive powers of two.")
  }
  if (!numeric_arg(normalize, 2L) || normalize[1] < 0 ||
      normalize[2] > 100 || normalize[1] >= normalize[2]) {
    .sg_abort("Choose two increasing percentiles from 0 to 100 for {.arg normalize}.")
  }
  if (!is.list(model_card) || is.data.frame(model_card) ||
      (length(model_card) && (is.null(names(model_card)) ||
       any(!nzchar(names(model_card))) || anyDuplicated(names(model_card))))) {
    .sg_abort("Provide a named {.arg model_card} list.")
  }
  metrics <- model_card[["evaluation"]] %||% list()
  if (!is.list(metrics)) .sg_abort("Model card evaluation must be a list.")
  if (!is.null(base_model) && (!is.character(base_model) ||
      length(base_model) != 1L || is.na(base_model) || !nzchar(trimws(base_model)))) {
    .sg_abort("Choose one pretrained {.arg base_model} or NULL.")
  }
  ts <- .sg_as_training_set(training_data)
  man <- ts$manifest
  if (!is.null(ts$path)) {
    saved <- .sg_read_json(file.path(ts$path, "dataset_manifest.json"))
    if (!identical(man$dataset_digest, saved$dataset_digest)) {
      .sg_abort("Prepared dataset and supplied manifest differ.",
                class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
    }
    man <- ts$manifest <- saved
  }
  sg_validate_training_manifest(man, mask_type = "instance")
  tiles <- .sg_training_tiles(ts, splits = c("train", "validation"))
  train <- Filter(function(t) identical(t$split, "train"), tiles)
  valid <- Filter(function(t) identical(t$split, "validation"), tiles)
  if (length(train) == 0L) {
    .sg_abort("The training split contains no tiles.",
              code = "VALIDATION_FAILED")
  }
  if (!length(valid)) {
    if (require_validation) {
      .sg_abort("The validation split contains no included tiles.")
    }
    cli::cli_warn("No validation tiles. Training data will be reused for monitoring and threshold selection.")
  }
  if (is.null(base_model) && any(man$tile_size %% (8 * grid) != 0)) {
    .sg_abort("StarDist tile size must be divisible by eight times the grid along each axis.")
  }
  for (t in c(train, valid)) {
    lab <- t$labels
    if (any(dim(lab) != man$tile_size) || any(!is.finite(t$image)) ||
        (if (is.matrix(t$image)) 1L else dim(t$image)[3L]) != length(man$channels)) {
      .sg_abort("Training needs full-sized tiles with finite intensities and matching channels.")
    }
    if (!is.integer(lab) || anyNA(lab) || any(lab < 0L)) {
      .sg_abort("Tile {.val {t$tile_id}} mask is not an integer label matrix.",
                code = "DTYPE_MISMATCH")
    }
    chk <- .sg_check_labels(lab, "instance", 4L)
    if (!chk$ok) {
      .sg_abort(c("Tile {.val {t$tile_id}} is not a valid instance mask.",
                  stats::setNames(.sg_cli_escape(chk$problems),
                                  rep("x", length(chk$problems)))),
                code = "NOT_INSTANCE_MASK")
    }
  }
  train_labels <- lapply(train, function(t) .sg_stardist_labels(t$labels))
  valid_labels <- lapply(valid, function(t) .sg_stardist_labels(t$labels))
  n_epochs <- as.integer(n_epochs)
  steps_per_epoch <- as.integer(steps_per_epoch)
  n_rays <- as.integer(n_rays)

  status <- .sg_backend_status("python-stardist")
  if (!status$available) {
    .sg_abort_unavailable("StarDist training (Python stardist + tensorflow)",
                          status$install_hint,
                          details = list(reason = status$reason))
  }
  save_path <- destination$save_path

  np <- reticulate::import("numpy", convert = FALSE)
  models <- tryCatch(reticulate::import("stardist.models", convert = FALSE),
                     error = function(e) .sg_abort_unavailable(
                       "StarDist training", status$install_hint,
                       details = list(reason = "stardist.models import failed")
                     ))
  tf <- reticulate::import("tensorflow", convert = FALSE)
  if (reticulate::py_has_attr(tf$keras$utils, "set_random_seed")) {
    tf$keras$utils$set_random_seed(as.integer(seed))
  } else {
    reticulate::py_set_seed(as.integer(seed))
    tf$random$set_seed(as.integer(seed))
  }
  to_np_image <- function(a) {
    if (length(dim(a)) == 2L) a <- array(a, dim = c(dim(a), 1L))
    storage.mode(a) <- "double"
    for (k in seq_len(dim(a)[3L])) {
      a[, , k] <- .sg_stardist_normalize(a[, , k], normalize)
    }
    np$array(a, dtype = np$float32)
  }
  to_np_mask <- function(l) np$array(l, dtype = np$int32)
  x_tr <- lapply(train, function(t) to_np_image(t$image))
  y_tr <- lapply(train_labels, to_np_mask)
  n_ch <- length(man$channels)
  if (verbose) {
    cli::cli_inform(c("i" = "Training StarDist on {length(train)} tile{?s} ({length(valid)} validation)."))
  }
  pretrained <- NULL
  if (!is.null(base_model)) {
    pretrained <- models$StarDist2D$from_pretrained(base_model)
    conf <- reticulate::import("copy", convert = FALSE)$deepcopy(pretrained$config)
    if (reticulate::py_to_r(conf$n_channel_in) != n_ch) {
      cli::cli_abort("The pretrained StarDist model channel count does not match the training data.")
    }
    conf$train_learning_rate <- learning_rate
    conf$train_epochs <- n_epochs
    conf$train_steps_per_epoch <- steps_per_epoch
    conf$train_patch_size <- reticulate::tuple(as.integer(man$tile_size),
                                              as.integer(man$tile_size))
  } else {
    conf <- models$Config2D(
      n_rays = n_rays, grid = as.integer(grid), n_channel_in = as.integer(n_ch),
      train_epochs = n_epochs, train_steps_per_epoch = steps_per_epoch,
      train_learning_rate = learning_rate,
      train_patch_size = as.integer(c(man$tile_size, man$tile_size))
    )
  }
  dir.create(save_path, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(save_path)) {
    cli::cli_abort("Could not create the StarDist output directory.")
  }
  save_path <- normalizePath(save_path, mustWork = TRUE)
  staging <- tempfile(".sg-training-", tmpdir = save_path)
  if (!dir.create(staging, mode = "0700")) .sg_abort("Could not stage StarDist training.")
  on.exit(unlink(staging, recursive = TRUE, expand = FALSE), add = TRUE)
  model <- models$StarDist2D(conf, name = name, basedir = staging)
  if (!is.null(pretrained)) {
    model$keras_model$set_weights(pretrained$keras_model$get_weights())
    initial_thresholds <- pretrained$thresholds$`_asdict`()
    model$thresholds <- initial_thresholds
    jsonlite::write_json(reticulate::py_to_r(initial_thresholds),
                         file.path(staging, name, "thresholds.json"),
                         auto_unbox = TRUE)
  }
  vdata <- if (length(valid)) {
    reticulate::tuple(lapply(valid, function(t) to_np_image(t$image)),
                      lapply(valid_labels, to_np_mask))
  } else {
    reticulate::tuple(x_tr, y_tr)
  }
  hist <- model$train(x_tr, y_tr, validation_data = vdata,
                      epochs = n_epochs, steps_per_epoch = steps_per_epoch)
  thresholds <- tryCatch({
    model$optimize_thresholds(vdata[[0]], vdata[[1]])
    # The backend returns a Python named tuple. Convert its mapping to
    # ordinary R values so the model card can survive JSON packaging.
    reticulate::py_to_r(model$thresholds$`_asdict`())
  }, error = function(e) NULL)
  loss <- tryCatch(unlist(reticulate::py_to_r(hist$history$loss)),
                   error = function(e) NULL)
  if (!is.numeric(loss) || length(loss) != n_epochs || any(!is.finite(loss))) {
    .sg_abort("StarDist did not return a finite training loss for each epoch.")
  }
  py_modules <- lapply(c(stardist = "stardist", tensorflow = "tensorflow",
                         csbdeep = "csbdeep", numpy = "numpy"), function(m) {
    tryCatch(as.character(reticulate::import(m)$`__version__`),
             error = function(e) NULL)
  })
  runtime <- .sg_runtime()
  runtime$python <- list(available = TRUE,
                         version = tryCatch(as.character(
                           reticulate::py_config()$version),
                           error = function(e) NULL),
                         modules = py_modules)
  card <- model_card
  card$purpose <- card$purpose %||% "Nucleus instance segmentation"
  card$channels <- man$channels
  card$target_pixel_size_um <- man$pixel_size$x
  card$input_value_semantics <- man$value_semantics
  card$normalization <- list(method = "percentile", low = normalize[1],
                             high = normalize[2], scope = "tile")
  metrics$prob <- thresholds$prob
  metrics$nms <- thresholds$nms
  card$evaluation <- metrics
  card$evaluation_split <- if (length(valid)) "validation" else "train"
  model_dir <- file.path(staging, name)
  weight_names <- unlist(lapply(c("train_checkpoint", "train_checkpoint_last"),
    function(key) reticulate::py_to_r(reticulate::py_get_attr(conf, key))))
  weight_paths <- file.path(model_dir, weight_names)
  if (!isTRUE(file.size(file.path(model_dir, "config.json")) > 0) ||
      !any(file.size(weight_paths) > 0 & !dir.exists(weight_paths), na.rm = TRUE)) {
    cli::cli_abort("StarDist training did not save a configuration and weights file.")
  }
  target <- file.path(save_path, name)
  fit <- new_sg_trained_model(
    model_path = target,
    backend = "stardist",
    base_model = base_model %||% "none",
    training_metrics = list(n_epochs = n_epochs,
                            steps_per_epoch = steps_per_epoch,
                            learning_rate = learning_rate,
                            n_training_tiles = length(train),
                            n_validation_tiles = length(valid),
                            loss = loss, seed = as.integer(seed),
                            timestamp = Sys.time()),
    model_card = card,
    runtime = runtime,
    dataset_manifest = man,
    representation = "directory"
  )
  fit$content_digest <- .sg_model_files_digest(model_dir)
  if (file.exists(target) || isTRUE(nzchar(Sys.readlink(target), keepNA = TRUE)) ||
      !file.rename(model_dir, target)) {
    .sg_abort("Could not save StarDist weights to a new model directory.",
              class = "sg_conflict_error", code = "DESTINATION_EXISTS")
  }
  fit
}

#' Coerce training input to an sg_training_set
#' @noRd
.sg_as_training_set <- function(x) {
  if (inherits(x, "sg_training_set")) return(x)
  if (is.character(x) && length(x) == 1L && dir.exists(x)) {
    man <- .sg_read_json(file.path(x, "dataset_manifest.json"))
    return(structure(list(manifest = man,
                          path = normalizePath(x, winslash = "/"),
                          tiles = NULL), class = "sg_training_set"))
  }
  .sg_abort(
    c("{.arg training_data} must be an sg_training_set or a prepared dataset directory.",
      "i" = "Use {.fn sg_prepare_training_data} first."),
    code = "VALIDATION_FAILED"
  )
}

#' Verify pixels after TIFF conversion of integers and single-channel arrays
#' @noRd
.sg_training_image_matches <- function(img, expected) {
  if (identical(.sg_array_digest(img), expected)) return(TRUE)
  if (is.matrix(img) &&
      identical(.sg_array_digest(array(img, c(dim(img), 1L))), expected)) {
    return(TRUE)
  }
  if (!is.integer(img) && all(is.finite(img)) &&
      all(abs(img) <= .Machine$integer.max) && all(img == trunc(img))) {
    storage.mode(img) <- "integer"
    return(.sg_training_image_matches(img, expected))
  }
  FALSE
}

#' Included tiles with pixels and labels (from memory or disk)
#' @noRd
.sg_training_tiles <- function(ts, splits = .sg_splits) {
  man <- ts$manifest
  out <- list()
  selected <- Filter(function(t) !isTRUE(t$excluded) && t$split %in% splits,
                     man$tiles)
  if (!is.null(ts$path)) {
    paths <- unlist(lapply(selected, function(t) c(t$image_path, t$mask_path)))
    if (length(paths) != 2L * length(selected) || anyDuplicated(paths)) {
      .sg_abort("Missing or repeated training tile paths.")
    }
    if (file.exists(file.path(ts$path, "integrity.json")) ||
        file.exists(file.path(ts$path, "checksums.sha256"))) {
      inv <- .sg_verify_inventory(ts$path, files = c("dataset_manifest.json", paths))
      if (!inv$ok) {
        .sg_abort("Training dataset integrity check failed.",
                  class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
      }
    }
  }
  for (t in selected) {
    shape <- as.integer(c(t$height, t$width))
    if (!is.null(ts$path)) {
      img <- .sg_read_tiff(.sg_resolve_in_root(ts$path, t$image_path))$data
      lab_t <- .sg_read_tiff(.sg_resolve_in_root(ts$path, t$mask_path))
      lab <- .sg_labels_from_tiff(lab_t, shape, .sg_checklist())
      pixels_ok <- .sg_training_image_matches(img, t$image_digest)
    } else {
      mem <- ts$tiles[[t$tile_id]]
      if (is.null(mem) || !identical(mem$split, t$split)) {
        .sg_abort("Missing or reassigned training tile {.val {t$tile_id}}.")
      }
      img <- mem$image
      lab <- mem$labels
      pixels_ok <- is.numeric(img) && identical(.sg_array_digest(img), t$image_digest)
    }
    if (!pixels_ok || !identical(dim(img)[1:2], shape) ||
        !identical(dim(lab), shape) || !is.integer(lab) ||
        !identical(.sg_array_digest(lab), t$mask_digest)) {
      .sg_abort("Tile {.val {t$tile_id}} differs from the prepared dataset.",
                class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
    }
    listed <- sort(vapply(t$objects, function(o) as.integer(o$label), 1L))
    if (!identical(unname(listed), as.integer(.sg_label_ids(lab)))) {
      .sg_abort("Tile {.val {t$tile_id}} has inconsistent object IDs.",
                code = "LEGEND_INCOMPLETE")
    }
    out[[length(out) + 1L]] <- list(tile_id = t$tile_id, split = t$split,
                                    image = img, labels = lab)
  }
  out
}

#' Predict with a trained model
#'
#' Backend-agnostic prediction facade. The model's backend selects the
#' protocol (`stardist.2d.v1` or `cellpose.2d.v1`); the run goes through
#' [sg_protocol_run()] so parameters are validated and recorded, the
#' backend is checked at the point of use, and the resulting mask is
#' **staged** with the model digest in its provenance. Predictions never
#' overwrite reviewed masks; use [sg_replace_mask()] to adopt a reviewed
#' result explicitly. A StarDist model's saved percentile levels and
#' detection thresholds are used unless overridden. Normalisation applies
#' to the entire selected channel at prediction time.
#'
#' @param model An `sg_trained_model` or the path of a `.segmantR` archive
#'   (loaded with integrity verification).
#' @param image An `sg_image`.
#' @param ... Protocol parameters (see `sg_protocol_schema(protocol)`).
#' @param protocol Optional protocol id overriding the backend default.
#' @param output `"mask"` or `"run"` (see [sg_protocol_run()]).
#'
#' @return A staged `sg_mask` or an `sg_run`.
#' @export
#' @examples
#' \donttest{
#' mdl <- new_sg_trained_model(tempfile("model"), backend = "stardist",
#'                             base_model = "none", training_metrics = list())
#' img <- sg_example_image("fluorescence_nuclei")
#' run <- sg_predict_model(mdl, img, output = "run")
#' # "unavailable" unless a Python with 'stardist' has been selected
#' # (see sg_setup_python())
#' run$record$status
#' }
sg_predict_model <- function(model, image, ..., protocol = NULL,
                             output = c("mask", "run")) {
  output <- match.arg(output)
  if (is.character(model) && length(model) == 1L) {
    model <- sg_load_model(model, allow_legacy = FALSE)
  }
  if (!inherits(model, "sg_trained_model")) {
    .sg_abort("{.arg model} must be an sg_trained_model or a .segmantR path.",
              code = "VALIDATION_FAILED")
  }
  protocol <- protocol %||% switch(model$backend,
                                   stardist = "stardist.2d.v1",
                                   cellpose = "cellpose.2d.v1")
  args <- list(...)
  if ("trained_model" %in% names(args)) {
    .sg_abort("Pass the fitted model only once.")
  }
  if (identical(protocol, "stardist.2d.v1")) {
    norm <- model$model_card$normalization
    thresholds <- model$model_card[["evaluation"]]
    defaults <- list(prob_thresh = thresholds[["prob"]], nms_thresh = thresholds[["nms"]])
    if (identical(norm$method, "percentile")) {
      defaults$normalize_low <- norm$low
      defaults$normalize_high <- norm$high
    }
    for (nm in setdiff(names(defaults), names(args))) args[[nm]] <- defaults[[nm]]
  }
  res <- do.call(sg_protocol_run, c(list(image = image, protocol = protocol,
                                         trained_model = model, output = output), args))
  add_digest <- function(mask) {
    if (is.null(mask)) return(mask)
    mask$provenance$model_digest <- model$bundle_digest %||%
      model$weights_digest %||% .sg_model_files_digest(model$model_path)
    mask
  }
  if (output == "mask") return(add_digest(res))
  res$mask <- add_digest(res$mask)
  res
}

#' Digest of model weight files (directory or single file)
#' @noRd
.sg_model_files_digest <- function(path) {
  if (is.null(path) || !file.exists(path)) return(NULL)
  if (isTRUE(file.info(path)$isdir)) {
    rel <- .sg_list_rel_files(path)
    if (length(rel) == 0L) return(NULL)
    return(sg_hash_assets(path)$bundle_digest)
  }
  paste0("sha256:", .sg_sha256_file(path))
}

#' Validate the destination before training or creating any output
#' @noRd
.sg_stardist_training_destination <- function(save_path, name) {
  if (!is.character(name) || length(name) != 1L || is.na(name) ||
      !nzchar(trimws(name)) || name %in% c(".", "..") ||
      grepl("[/\\\\]", name)) {
    cli::cli_abort("{.arg name} must be a single model directory name.")
  }
  if (is.null(save_path)) save_path <- tempfile("stardist_")
  if (!is.character(save_path) || length(save_path) != 1L ||
      is.na(save_path) || !nzchar(save_path) ||
      (file.exists(save_path) && !dir.exists(save_path))) {
    cli::cli_abort("{.arg save_path} must name an output directory.")
  }
  target <- file.path(save_path, name)
  if (file.exists(target) || isTRUE(nzchar(Sys.readlink(target), keepNA = TRUE))) {
    cli::cli_abort("The requested StarDist model destination already exists; choose a new name or save_path.")
  }
  list(save_path = save_path, name = name)
}

# StarDist's radial target kernel converts labels to uint16. Remap only
# working copies after validating the original tiles against the manifest.
.sg_stardist_labels <- function(labels) {
  ids <- .sg_label_ids(labels)
  if (length(ids) > 65535L) {
    .sg_abort("StarDist supports at most 65,535 instances per tile.",
              code = "DTYPE_MISMATCH")
  }
  matrix(match(labels, ids, nomatch = 0L), nrow(labels), ncol(labels))
}

# Apply the same transform before conversion to float32 at fit and inference.
.sg_stardist_normalize <- function(ch, percentiles) {
  if (!all(is.finite(ch))) .sg_abort("StarDist requires finite intensities.")
  q <- as.double(stats::quantile(ch, percentiles / 100, names = FALSE, type = 7))
  if (q[2] == q[1]) q <- as.double(range(ch))
  if (q[2] == q[1]) return(matrix(0, nrow(ch), ncol(ch)))
  x <- (ch - q[1]) / (q[2] - q[1])
  if (!is.finite(diff(q)) || !all(is.finite(x)) || any(abs(x) > 3.402823466e38)) {
    .sg_abort("Normalised intensities exceed the StarDist float32 range.")
  }
  x
}
