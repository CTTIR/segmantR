#' Exchange an image and instance mask with Masque
#'
#' Write a single plane for offline editing on a tablet and stage its return.
#' The file contains an 8-bit PNG preview at the original array dimensions,
#' exact integer labels and a manifest. The original measurements, calibration,
#' review history and legend stay in R. The optional packages `png` and
#' `zip` (version 3.0.0 or later) are required.
#'
#' @param image An `sg_image`. On return supply the original image, including
#'   all channels. Omit only for a file created independently on the tablet.
#' @param mask An instance `sg_mask` in the same frame and plane. Use `NULL` to
#'   start with a blank mask. On return supply the same mask used for export.
#' @param path Local path to a `.masque` file. Export requires a new file.
#' @param name Non-blank display name of up to 160 UTF-8 bytes.
#'   Use a name that contains no sensitive information.
#' @param channels One or three one-based channel indices for a greyscale
#'   or RGB preview, in display order. Values outside the unit interval
#'   trigger a joint linear rescaling of the selected channels. A constant
#'   outside that interval produces a black preview.
#'
#' @details
#' Keep the R originals. A linked file is checked against the source pixels,
#' frame, mask revision, legend and review record before staging. Surviving
#' labels retain their object IDs and classes. Newly allocated labels receive
#' new IDs and no class. Recompute measurements after editing the geometry.
#' Changes to review state on the tablet never confer reviewed status in R.
#'
#' A file created from an independent PNG or JPEG has no R source. Import it
#' with `sg_import_masque(path)` to use the preview as an uncalibrated image.
#' Files are unencrypted. Checksums detect corruption but do not authenticate
#' the person returning the file.
#'
#' The `etabli-masque-v1` format permits up to 4,194,304 pixels, 8,192 per
#' side and 50,000 objects. Each positive integer must identify a single
#' four-connected component. Zero is background. Missing support and
#' non-finite preview values are rejected. For the neutral interchange
#' format use [sg_export_interchange()] and [sg_import_interchange()].
#'
#' @return `sg_export_masque()` returns `path` invisibly.
#'   `sg_import_masque()` returns a list with `image`, the staged `mask`,
#'   the display `name`, a logical `reviewed_on_device` and `snapshot`.
#'   The snapshot is a separately staged earlier device review if included
#'   in a draft, or `NULL`. The inputs are unchanged.
#' @seealso [sg_mask_status()], [sg_review_mask()], [sg_replace_mask()], [sg_app()]
#' @export
#' @examples
#' if (requireNamespace("png", quietly = TRUE) &&
#'     requireNamespace("zip", quietly = TRUE) &&
#'     utils::packageVersion("zip") >= "3.0.0") {
#'   image <- sg_example_image("fluorescence_nuclei")
#'   original <- sg_segment_threshold(image, min_area = 5L)
#'   path <- tempfile(fileext = ".masque")
#'   sg_export_masque(image, original, path, name = "Nuclei")
#'   back <- sg_import_masque(path, image, original)
#'   sg_mask_status(back$mask)$status
#'   unlink(path)
#' }
sg_export_masque <- function(image, mask = NULL, path, name = "Segmentation",
                             channels = 1L) {
  .sg_masque_require()
  if (missing(path) || !.sg_masque_string(path) || !.sg_masque_name(name)) {
    .sg_abort("Provide a local file path and a display name of up to 160 UTF-8 bytes.")
  }
  if (file.exists(path)) {
    .sg_abort("Choose a new file. The destination already exists.",
              class = "sg_conflict_error", code = "DESTINATION_EXISTS")
  }
  ref <- .sg_masque_reference(image, mask, channels)
  .sg_masque_io({
    preview <- png::writePNG(ref$preview)
    # Pixel (x, y) occupies bytes 4 * (y * width + x) to offset + 3.
    raster <- writeBin(as.vector(t(ref$mask$labels)), raw(), size = 4L,
                       endian = "little")
    manifest <- list(
      format = "etabli-masque-v1", name = enc2utf8(name),
      width = ncol(ref$mask$labels), height = nrow(ref$mask$labels),
      image_sha256 = .sg_sha256(preview), labels_sha256 = .sg_sha256(raster),
      next_id = max(ref$mask$labels) + 1, reviewed = ref$reviewed,
      source = ref$source
    )
    .sg_masque_write(path, manifest, preview, raster)
  }, write = TRUE)
  invisible(path)
}

#' @rdname sg_export_masque
#' @export
sg_import_masque <- function(path, image = NULL, mask = NULL) {
  .sg_masque_require()
  if (missing(path) || !.sg_masque_string(path) || !file.exists(path) ||
      !utils::file_test("-f", path) || !.sg_masque_count(file.size(path), 64 * 2^20)) {
    .sg_abort("Choose a local Masque file of at most 64 MiB.")
  }
  doc <- .sg_masque_io(.sg_masque_read(normalizePath(path, mustWork = TRUE)))
  meta <- doc$manifest
  source <- meta[["source"]]
  ref <- NULL
  if (is.null(source)) {
    if (!is.null(image) || !is.null(mask)) {
      .sg_abort("This file is independent. Import it without an image or mask.",
                class = "sg_conflict_error", code = "REVISION_CONFLICT")
    }
    image <- new_sg_image(
      doc$preview,
      channels = if (is.matrix(doc$preview)) "Gray" else c("R", "G", "B"),
      id = paste0("masque-", substr(meta$image_sha256, 1L, 16L)),
      source_digest = paste0("sha256:", meta$image_sha256)
    )
  } else {
    if (is.null(image)) {
      .sg_abort("This file requires the original image and any mask used for export.",
                class = "sg_conflict_error", code = "REVISION_CONFLICT")
    }
    ref <- .sg_masque_reference(image, mask, unlist(source$channels, use.names = FALSE))
    if (!identical(source[names(ref$source)], ref$source)) {
      .sg_abort("The source image, mask, legend or review has changed.",
                class = "sg_conflict_error", code = "REVISION_CONFLICT")
    }
    if (!identical(dim(doc$preview), dim(ref$preview)) ||
        any(round(doc$preview * 255) != round(ref$preview * 255))) {
      .sg_masque_invalid("The preview does not match the source image.")
    }
  }

  # Build a shared legend for both planes. A new object present in both
  # must keep the same identity even when its boundary has changed.
  ids <- sort(union(doc$active$ids, doc$snapshot$ids))
  previous <- ref$legend
  if (is.null(previous)) {
    previous <- tibble::tibble(label = integer(), object_id = character(),
                               class = character(), name = character())
  }
  index <- match(ids, previous$label)
  fresh <- is.na(index)
  ceiling_id <- max(0L, previous$label)
  if (meta$next_id <= ceiling_id || any(ids[fresh] <= ceiling_id)) {
    .sg_masque_invalid("The file reuses a reserved instance number.")
  }
  legend <- previous[index, , drop = FALSE]
  if (any(fresh)) {
    frame <- source$image %||% meta$image_sha256
    keys <- vapply(ids[fresh], function(id) {
      .sg_uuid_from_key(c("masque", frame, meta$labels_sha256, id))
    }, character(1))
    if (any(keys %in% previous$object_id) || anyDuplicated(keys)) {
      .sg_masque_invalid("Conflicting object identifiers.")
    }
    legend$label[fresh] <- ids[fresh]
    legend$object_id[fresh] <- keys
  }
  image_key <- source$image %||% .sg_masque_image_key(image)
  stage <- function(plane, reviewed) {
    if (is.null(plane)) return(NULL)
    provenance <- ref$mask$provenance %||% list()
    provenance$connectivity <- 4L
    provenance$masque <- list(
      source_image = image_key,
      channels = unlist(source$channels, use.names = FALSE),
      image_sha256 = meta$image_sha256, labels_sha256 = plane$sha,
      reviewed_on_device = reviewed
    )
    candidate <- new_sg_mask(
      plane$labels, image_id = if (is.null(ref)) image$id else ref$mask$image_id,
      legend = legend[match(plane$ids, legend$label), , drop = FALSE],
      origin = image$origin, plane = image$plane, provenance = provenance,
      model_info = list(method = "etabli-masque")
    )
    sg_stage_mask(candidate, source = "Masque", parent = ref$mask)
  }
  list(image = image, mask = stage(doc$active, meta$reviewed),
       name = meta$name, reviewed_on_device = meta$reviewed,
       snapshot = stage(doc$snapshot, TRUE))
}

.sg_masque_require <- function() {
  if (!requireNamespace("png", quietly = TRUE) ||
      !requireNamespace("zip", quietly = TRUE) ||
      utils::packageVersion("zip") < "3.0.0") {
    .sg_abort_unavailable("Masque exchange",
      "Install the packages {.pkg png} and {.pkg zip} (version 3.0.0 or later).")
  }
}

.sg_masque_invalid <- function(message = "Invalid Masque file.") {
  .sg_abort(message, class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
}

.sg_masque_io <- function(expr, write = FALSE) {
  # Do not expose paths or decoder diagnostics to the Shiny session.
  fail <- function(e) {
    if (inherits(e, "sg_error")) stop(e)
    if (write) .sg_abort("Could not write the Masque file. Check the destination.")
    .sg_masque_invalid("Could not read the Masque archive or one of its entries.")
  }
  tryCatch(expr, warning = fail, error = fail)
}

.sg_masque_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
}

.sg_masque_name <- function(x) {
  if (!.sg_masque_string(x)) return(FALSE)
  name <- enc2utf8(x)
  # Match the tablet's rejection of whitespace-only display names, including
  # non-breaking and ideographic spaces. Preserve the actual display string.
  validUTF8(name) && nchar(name, type = "bytes") <= 160L &&
    nzchar(trimws(name, whitespace = "[\\h\\v]"))
}

.sg_masque_count <- function(x, limit) {
  is.numeric(x) && length(x) == 1L && is.finite(x) &&
    x > 0 && x <= limit && x == floor(x)
}

.sg_masque_dimensions <- function(width, height) {
  if (!.sg_masque_count(width, 8192L) || !.sg_masque_count(height, 8192L) ||
      width * height > 2^22) {
    .sg_abort("Masque supports up to 4,194,304 pixels and 8,192 per side.",
              code = "DIMENSION_MISMATCH")
  }
}

.sg_masque_ids <- function(labels) {
  if (!is.matrix(labels) || !is.integer(labels) || anyNA(labels) ||
      any(labels < 0L)) {
    .sg_abort("Expected non-negative integer labels.", code = "DTYPE_MISMATCH")
  }
  ids <- .sg_label_ids(labels)
  if (length(ids) > 50000L) .sg_abort("At most 50,000 instances are supported.")
  if (length(ids)) {
    # Each component has a distinct root pixel. Count roots directly to
    # avoid constructing a pair of integers for every foreground pixel.
    roots <- .sg_components_by_value(labels, connectivity = 4L)
    if (length(unique(roots[labels > 0L])) != length(ids)) {
      .sg_abort("Each instance must form one four-connected region.",
                code = "NOT_INSTANCE_MASK")
    }
  }
  ids
}

.sg_masque_reference <- function(image, mask, channels) {
  .sg_assert_image(image)
  px <- image$pixels
  .sg_masque_dimensions(ncol(px), nrow(px))
  if (is.null(mask)) {
    mask <- new_sg_mask(matrix(0L, nrow(px), ncol(px)), image_id = image$id,
                        plane = image$plane, origin = image$origin)
  }
  .sg_assert_mask(mask)
  if (!identical(mask$mask_type, "instance")) {
    .sg_abort("Masque requires an instance mask.", code = "NOT_INSTANCE_MASK")
  }
  if (!identical(dim(px)[1:2], dim(mask$labels)) ||
      !identical(image$plane, mask$plane) ||
      !identical(image$origin, mask$origin) ||
      (!is.null(mask$image_id) && !identical(.sg_image_id(image), mask$image_id))) {
    .sg_abort("Image and mask must have the same frame, identity and plane.",
              code = "DIMENSION_MISMATCH")
  }
  support <- mask$provenance$hsi_valid
  if ((!is.null(image$metadata$hsi_valid) && !isTRUE(all(.sg_support(image)))) ||
      (!is.null(support) && (!is.logical(support) ||
        !identical(dim(support), dim(mask$labels)) || !isTRUE(all(support))))) {
    .sg_abort("Masque requires full support for the image and mask.")
  }
  ids <- .sg_masque_ids(mask$labels)
  legend <- sg_mask_legend(mask)
  if (!identical(sort(legend$label), ids) || anyNA(legend$object_id) ||
      any(!nzchar(trimws(legend$object_id))) || anyDuplicated(legend$object_id)) {
    .sg_abort("Provide one unique object ID for each label.", code = "LEGEND_INCOMPLETE")
  }
  status <- sg_mask_status(mask)
  if (!status$consistent) {
    .sg_abort("The reviewed mask has been modified.",
              class = "sg_conflict_error", code = "REVISION_CONFLICT")
  }
  image_key <- .sg_check_mask_source(image, mask)
  channels <- .sg_whole(channels)
  depth <- if (is.matrix(px)) 1L else dim(px)[3L]
  if (!length(channels) %in% c(1L, 3L) || any(channels > depth)) {
    .sg_abort("Choose one channel or three RGB channels.", code = "PARAMETER_OUT_OF_RANGE")
  }
  if (is.matrix(px)) dim(px) <- c(dim(px), 1L)
  selected <- px[, , channels, drop = FALSE]
  if (!all(is.finite(selected))) .sg_abort("Preview intensities must be finite.")
  limits <- as.double(range(selected))
  if (limits[1] < 0 || limits[2] > 1) {
    span <- diff(limits)
    if (!is.finite(span)) .sg_abort("Cannot scale this intensity range.")
    if (span == 0) span <- 1
    selected <- (selected - limits[1]) / span
  }
  shape <- c(nrow(px), ncol(px), if (length(channels) == 3L) 3L)
  preview <- array(round(as.double(selected) * 255) / 255, shape)

  # Version 1 binds the original R objects without sending their metadata.
  fingerprint <- function(x) digest::digest(x, algo = "sha256", serializeVersion = 2L)
  source <- list(
    image = image_key,
    mask = fingerprint(list(mask$id, mask$image_id, mask$review, legend)),
    revision = status$revision, channels = as.list(channels)
  )
  list(mask = mask, source = source, preview = preview, legend = legend,
       reviewed = identical(status$status, "reviewed"))
}

.sg_masque_image_key <- function(image) {
  fields <- c("pixels", "channels", "id", "resolution", "plane", "origin",
              "bands", "value_semantics", "source_digest", "transform_digest")
  digest::digest(unclass(image)[fields], algo = "sha256", serializeVersion = 2L)
}

# A returned proposal can have both a model origin and a tablet origin.
# Re-exporting it must not replace a stale binding with a new one.
.sg_check_mask_source <- function(image, mask) {
  key <- .sg_masque_image_key(image)
  for (record in list(mask$provenance$masque, mask$provenance$hitl)) {
    if (!is.null(record$source_image) && !identical(record$source_image, key)) {
      .sg_abort("Image content or calibration has changed since annotation.",
                class = "sg_conflict_error", code = "REVISION_CONFLICT")
    }
  }
  key
}
