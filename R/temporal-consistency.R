#' Measure foreground agreement between adjacent spectral frames
#'
#' @inheritParams sg_from_hsi_block
#' @param masks List in block order. Each element is an instance mask made
#'   directly from the corresponding [sg_from_hsi_block()] image with all
#'   selected bands. Use `NULL` for a missing mask to retain the gap.
#' @param min_coverage Required common fraction of the full image grid.
#'   The default requires complete support. Zero still requires at least one
#'   common pixel.
#' @param max_interval Largest accepted elapsed time in the units of
#'   `block$frames$time`. Set this from the acquisition protocol.
#' @details Use one fixed segmentation protocol on a common sensor grid.
#'   Each provided mask is checked with [sg_instance_proposals()]. A pair
#'   requires consecutive original slots in one sequence, acquisition, clock
#'   and segment, with increasing ordered times. Gaps and boundaries are
#'   retained. Positive labels are foreground, irrespective of local ID.
#'   Motion, exposure changes and model instability may all change agreement.
#'   This diagnostic performs no registration, tracking or accuracy assessment.
#' @return A data frame with one row per neighbouring pair. `common`,
#'   `unknown` and `excluded` partition the grid using joint logical support
#'   (a known exclusion takes precedence). `coverage` is common pixels divided
#'   by all pixels. Dice, Jaccard and changed fraction use only common pixels.
#'   Both foregrounds empty gives `status = "empty"`. All non-`"ok"` rows
#'   have missing scores. Slots, frame identifiers and mask revisions are
#'   retained for audit.
#' @export
sg_temporal_consistency <- function(block, masks, min_coverage = 1,
                                    max_interval = Inf) {
  f <- block$frames
  if (!is.data.frame(f) || nrow(f) < 2L || !is.list(masks) ||
        !is.null(dim(masks)) || length(masks) != nrow(f)) {
    .sg_abort("Supply at least two frames and one mask entry per frame.")
  }
  if (!is.numeric(min_coverage) || length(min_coverage) != 1L ||
        !is.null(dim(min_coverage)) || !is.null(dim(max_interval)) ||
        !is.finite(min_coverage) || min_coverage < 0 || min_coverage > 1 ||
        !is.numeric(max_interval) || length(max_interval) != 1L ||
        is.na(max_interval) || max_interval <= 0) {
    .sg_abort("Expected coverage in [0, 1] and a positive time limit.")
  }
  ids <- c("acquisition_id", "sequence_id", "clock_id", "segment")
  required <- c(ids, "time", "timing_quality", "slot", "frame_id")
  fields <- c(required, intersect(c("break_before", "state"), names(f)))
  vector_field <- function(x) is.atomic(x) && is.null(dim(x))
  if (!all(required %in% names(f)) || !is.numeric(f$time) ||
        !all(vapply(f[fields], vector_field, logical(1))) ||
        any(diff(.sg_whole(f$slot)) <= 0)) {
    .sg_abort("Expected increasing original slots and frame timing metadata.")
  }

  previous <- settings <- NULL
  rows <- vector("list", nrow(f) - 1L)
  for (i in seq_len(nrow(f))) {
    image <- sg_from_hsi_block(block, f$slot[i])
    current <- NULL
    if (!is.null(masks[[i]])) {
      current <- sg_instance_proposals(masks[[i]], image, f$slot[i])
      if (is.null(settings)) settings <- current$model
      if (!identical(settings, current$model)) {
        .sg_abort("Segmentation settings differ between frames.")
      }
    }
    if (i > 1L) {
      rows[[i - 1L]] <- .sg_pair_agreement(
        f[c(i - 1L, i), , drop = FALSE], ids, previous, current,
        min_coverage, max_interval
      )
    }
    previous <- current
  }
  do.call(rbind, rows)
}

.sg_pair_agreement <- function(f, ids, a, b, coverage, limit) {
  out <- data.frame(
    from = f$slot[1], to = f$slot[2],
    frame_from = f$frame_id[1], frame_to = f$frame_id[2],
    revision_from = a$revision %||% NA_character_,
    revision_to = b$revision %||% NA_character_,
    status = "ok", elapsed = NA_real_, common = NA_integer_,
    unknown = NA_integer_, excluded = NA_integer_, coverage = NA_real_,
    dice = NA_real_, jaccard = NA_real_, changed_fraction = NA_real_
  )
  same <- function(x) {
    if (is.numeric(x) && !all(is.finite(x))) return(FALSE)
    !anyNA(x) && all(nzchar(trimws(as.character(x)))) && x[1] == x[2]
  }
  if (diff(f$slot) != 1) {
    out$status <- "gap"
  } else if (!all(vapply(f[ids], same, logical(1))) ||
               (!is.null(f$break_before) && !isFALSE(f$break_before[2]))) {
    out$status <- "boundary"
  } else if (!is.null(f$state) && !all(f$state %in% "present")) {
    out$status <- "unavailable"
  } else if (!all(is.finite(f$time)) || !is.finite(diff(f$time)) ||
               diff(f$time) <= 0 ||
               !f$timing_quality[1] %in% c("start", "ordered") ||
               !f$timing_quality[2] %in% "ordered") {
    out$status <- "timing"
  } else if (diff(f$time) > limit) {
    out$status <- "interval"
  } else if (is.null(a) || is.null(b)) {
    out$status <- "missing_mask"
  } else {
    out$elapsed <- diff(f$time)
    joint <- a$support & b$support
    valid <- joint & !is.na(joint)
    out$common <- sum(valid)
    out$unknown <- sum(is.na(joint))
    out$excluded <- sum(!joint, na.rm = TRUE)
    out$coverage <- mean(valid)
    left <- a$labels[valid] > 0
    right <- b$labels[valid] > 0
    if (!any(valid)) {
      out$status <- "no_support"
    } else if (out$coverage < coverage) {
      out$status <- "low_support"
    } else if (!any(left | right)) {
      out$status <- "empty"
    } else {
      intersection <- sum(left & right)
      out$dice <- 2 * intersection / (sum(left) + sum(right))
      out$jaccard <- intersection / sum(left | right)
      out$changed_fraction <- mean(left != right)
    }
  }
  out
}
