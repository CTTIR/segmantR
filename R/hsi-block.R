.sg_whole <- function(x) {
  if (!is.numeric(x) || !length(x) || any(!is.finite(x)) ||
      any(x != trunc(x) | x < 1 | x > .Machine$integer.max)) {
    .sg_abort("Expected finite positive whole indices.")
  }
  as.integer(x)
}

.sg_support <- function(image, channels = NULL, preserve_unknown = FALSE) {
  v <- image$metadata$hsi_valid
  d <- dim(image$pixels)
  if (is.null(v)) return(matrix(TRUE,d[1],d[2]))
  if (!is.logical(v) || !identical(dim(v),d)) .sg_abort("Stale spectral support.")
  if (!preserve_unknown) v[is.na(v)] <- FALSE
  if (length(d) == 2L) return(v)
  apply(v[,,channels %||% seq_len(d[3]),drop=FALSE], c(1,2), all)
}

# Bind each proposal to the signal, selected input channels and evidence
# actually used for segmentation, even if another file repeats the frame ID.
.sg_segmentation_provenance <- function(image, channels, valid) {
  if (is.null(image$metadata$hsi_valid)) return(list())
  key <- digest::digest(list(
    image$source_digest, image$transform_digest, image$origin, image$plane,
    image$id, image$bands, image$value_semantics, image$provenance$spectral,
    image$metadata$quantity, image$metadata$hsi_frame, image$metadata$hsi_geometry,
    image$metadata$hsi_quality, image$metadata$hsi_stored_quality,
    image$metadata$hsi_valid, image$metadata$hsi_uncertainty,
    image$pixels, as.integer(channels)
  ), algo = "sha256", serializeVersion = 2L)
  list(hsi_transform = image$transform_digest, hsi_valid = valid,
       hsi_input_digest = key)
}

#' Exchange a bounded spectral plane and its per-frame instance proposals
#'
#' Slot numbers are one-based original positions. Conversion preserves stored
#' intensities. Shared validity and the native quality codes remain separate.
#' Derived ratios on checked blocks require calibrated values. Restrict a
#' proposal to one acquisition and a matching plane before temporal association.
#' Reference calibration requires verification through hypervideoR. The
#' image metadata retains per-band standard uncertainties in hsi_uncertainty.
#' Ratios and band means require a new uncertainty model and omit this field.
#' @param block A plain list with values and logical valid arrays in row,
#'   column, band, slot order, spatial and band_valid masks, frame and band
#'   tables, quantity, provenance and geometry.
#' @param slot_id Original slot. Optional for a singleton.
#' @param selection Unique positions in the selected band table.
#' @param mask An instance mask in the image grid.
#' @param image A checked spectral image or channel derived from it.
#' @param slot Optional expected original slot number.
#' @return An sg_image or a portable proposal list containing the original
#'   instance labels, usable support, clipping, frame identity and revision.
#'   Proposals carry source provenance, quantity, tri-state `support` and
#'   a binary `valid` mask that excludes unknowns. Native support allows
#'   descriptive segmentation only. Review each proposal separately.
#' @export
sg_from_hsi_block <- function(block, slot_id = NULL, selection = NULL) {
  if (!is.null(block$provenance[["observation_sha256"]])) {
    verify <- .sg_observation_validator()
    if (!isTRUE(verify(block))) .sg_abort("Invalid spectral observation receipt.")
  }
  f <- block$frames
  d <- dim(block$values)
  g <- block$geometry
  if (!is.numeric(block$values) || length(d) != 4L || any(d < 1L) ||
      !is.logical(block$valid) || !identical(dim(block$valid), d) ||
      !is.logical(block$spatial) || !identical(dim(block$spatial),d[c(1,2,4)]) ||
      !is.logical(block$band_valid) || !identical(dim(block$band_valid),d[3:4]) ||
      !is.data.frame(f) || nrow(f) != d[4] || !is.character(f$frame_id) ||
      anyNA(f$frame_id) || anyDuplicated(f$frame_id) || anyDuplicated(.sg_whole(f$slot)) ||
      !is.data.frame(block$bands) || nrow(block$bands) != d[3] ||
      anyDuplicated(.sg_whole(block$bands$native_index)) ||
      !is.numeric(g$origin) || length(g$origin) != 2L || any(!is.finite(g$origin)) ||
      !is.numeric(g$transform) || !identical(dim(g$transform), c(3L,3L)) ||
      any(!is.finite(g$transform)) || det(g$transform) == 0) .sg_abort("Invalid spectral block.")
  if (is.null(slot_id) && nrow(f) == 1L) slot_id <- f$slot
  if (length(slot_id) != 1L || !.sg_whole(slot_id) %in% f$slot) .sg_abort("Select one known slot.")
  i <- match(slot_id,f$slot)
  j <- .sg_whole(selection %||% seq_len(d[3]))
  if (any(j > d[3]) || anyDuplicated(j)) .sg_abort("Unknown or duplicate band.")
  b <- block$bands[j,,drop=FALSE]
  b$wavelength_nm <- b$wavelength
  if (!is.null(b$fwhm)) b$fwhm_nm <- b$fwhm
  dims <- c(d[1:2],length(j))
  v <- array(block$values[,,j,i,drop=FALSE],dims)
  ok <- array(block$valid[,,j,i,drop=FALSE],dims) & is.finite(v)
  ok <- ok & as.vector(block$spatial[,,i])
  for (k in seq_along(j)) ok[,,k] <- ok[,,k] & block$band_valid[j[k],i]
  quantity <- block$quantity
  .sg_native_support(block)
  uncertainty <- .sg_reference_uncertainty(block)
  unit <- if (!identical(quantity$unit, "native") && isTRUE(quantity$applied) &&
              quantity$domain %in% .sg_value_semantics) {
    quantity$domain
  } else "unknown"
  sha <- block$provenance$source_sha256
  if (length(sha) != 1L || !is.character(sha) || is.na(sha) || !nzchar(sha)) .sg_abort("Missing source digest.")
  quality <- block$quality
  if (!is.null(quality)) {
    if (!identical(dim(quality),d[c(1,2,4)])) .sg_abort("Mismatched quality dimensions.")
    quality <- matrix(quality[,,i],d[1],d[2])
  }
  original <- block[["stored_quality"]]
  if (!is.null(original)) {
    if (!is.numeric(original) || !identical(dim(original), d[c(1,2,4)])) {
      .sg_abort("Invalid original quality plane.")
    }
    original <- matrix(original[,,i],d[1],d[2])
    ok <- ok & as.vector(original == 0L)
  }
  if (!is.null(uncertainty)) {
    uncertainty <- array(uncertainty[,,j,i,drop=FALSE], dims)
  }
  new_sg_image(v, channels = paste0("band_",b$native_index), bands = b,
    metadata = list(hsi_valid = ok, hsi_quality = quality, hsi_geometry = g,
                    hsi_uncertainty = uncertainty,
                    hsi_stored_quality = original, hsi_frame = f[i,,drop=FALSE],
                    quantity = quantity),
    id = f$frame_id[i], plane = list(t = slot_id - 1L),
    origin = list(x = g$origin[1], y = g$origin[2]), value_semantics = unit,
    source_digest = paste0("sha256:",sub("^sha256:", "",sha)),
    transform_digest = .sg_digest_json(list(geometry=g, bands=I(b$native_index),
      quantity=quantity, interpretation=block$provenance$interpretation,
      product=block$provenance$product, support=.sg_array_digest(ok))),
    provenance = list(spectral = block$provenance))
}

#' @rdname sg_from_hsi_block
#' @export
sg_instance_proposals <- function(mask, image, slot = NULL) {
  .sg_assert_mask(mask)
  .sg_assert_image(image)
  f <- image$metadata$hsi_frame
  if (!is.data.frame(f) || nrow(f) != 1L || !identical(mask$mask_type,"instance") ||
      !identical(dim(mask$labels),dim(image$pixels)[1:2]) ||
      !identical(mask$image_id,image$id) ||
      !identical(mask$origin,image$origin) || !identical(mask$plane$t,image$plane$t) ||
      !identical(mask$provenance$hsi_transform,image$transform_digest) ||
      (!is.null(slot) && (length(slot) != 1L || !isTRUE(slot == f$slot)))) {
    .sg_abort("Instance mask, transform or slot does not match the checked image.")
  }
  channels <- .sg_whole(c(mask$model_info$channel, mask$model_info$membrane_channel))
  support <- .sg_support(image, channels, preserve_unknown = TRUE)
  valid <- support & !is.na(support)
  binding <- .sg_segmentation_provenance(image, channels, valid)
  if (is.null(binding$hsi_input_digest) ||
      !identical(binding$hsi_input_digest, mask$provenance$hsi_input_digest) ||
      !identical(valid, mask$provenance$hsi_valid)) {
    .sg_abort("Changed or unbound spectral inputs. Segment the checked image again.")
  }
  x <- mask$labels
  if (any(x[!valid] != 0L)) .sg_abort("Instances include excluded pixels.")
  edge <- unique(c(x[c(1,nrow(x)),],x[,c(1,ncol(x))]))
  staged <- sg_stage_mask(mask, source="spectral proposal")
  ids <- .sg_label_ids(x)
  list(slot = f$slot, frame_id = f$frame_id, frame = f,
       labels = x, valid = valid, support = support, quality = image$metadata$hsi_quality,
       stored_quality = image$metadata$hsi_stored_quality,
       quantity = image$metadata$quantity, provenance = image$provenance,
       instances = data.frame(local_id = ids, clipped = ids %in% edge,
                              confidence = rep(NA_real_,length(ids))),
       transform_digest = image$transform_digest,
       source_digest = image$source_digest, geometry = image$metadata$hsi_geometry,
       revision = sg_mask_revision(staged), status = "staged", model = mask$model_info)
}

# Verify the portable native-v1 receipt without opening a device or SDK.
.sg_native_support <- function(b) {
  p <- b$provenance
  f <- b$frames
  if (!identical(p$policy, "native") && is.null(p[["support"]]) &&
      is.null(p$support_digest) && is.null(f$support_scope) &&
      is.null(f$support_reason)) return(FALSE)
  evidence <- list(scope = "native", calibrated = FALSE, rule = "native-v1")
  quantity <- list(domain = "unknown", unit = "native", gain = NA_real_,
                   offset = NA_real_, applied = FALSE)
  key <- digest::digest(list(
    p$product, f$support_reason, f$frame_flags, f$slot, f$time,
    b$quality, b$valid, b$spatial, b$band_valid
  ), algo = "sha256", serializeVersion = 2L)
  if (!identical(p$policy, "native") || !identical(p[["support"]], evidence) ||
      !identical(f$support_scope, rep("native", nrow(f))) ||
      !is.character(f$support_reason) || anyNA(f$support_reason) ||
      any(!nzchar(f$support_reason)) || !identical(b$quantity, quantity) ||
      !identical(key, p$support_digest)) {
    .sg_abort("Missing or inconsistent native support. Read the original block again.")
  }
  TRUE
}

# A receipt must be verified before selecting any part of the source.
.sg_reference_uncertainty <- function(b) {
  if (
    !"uncertainty" %in% names(b) &&
      !"calibration" %in% names(b$provenance) &&
      !"calibration_id" %in% names(b$frames)
  ) {
    return(NULL)
  }
  check <- .sg_reference_validator()
  u <- b[["uncertainty"]]
  if (!isTRUE(check(b)) || !is.double(u) ||
        !identical(dim(u), dim(b$values))) {
    .sg_abort("Invalid reference calibration or uncertainty.")
  }
  u
}

.sg_observation_validator <- function() {
  pkg <- "hypervideoR"
  validator <- "hv_validate_block"
  if (!requireNamespace(pkg, quietly = TRUE) ||
      !validator %in% getNamespaceExports(pkg)) {
    .sg_abort("Update hypervideoR to verify spectral observations.")
  }
  getExportedValue(pkg, validator)
}

.sg_reference_validator <- function() {
  pkg <- "hypervideoR"
  validator <- "hv_validate_calibration"
  if (!requireNamespace(pkg, quietly = TRUE) ||
      !validator %in% getNamespaceExports(pkg)) {
    .sg_abort("Update hypervideoR to verify reference calibration.")
  }
  getExportedValue(pkg, validator)
}
