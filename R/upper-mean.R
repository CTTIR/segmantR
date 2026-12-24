#' Measure the upper tail of one channel within each object
#'
#' Computes a separate type-7 quantile in each positive label and averages
#' intensities at or above that threshold. Ties are retained, so the selected
#' fraction can exceed one minus the requested probability. Unsupported or
#' non-finite pixels never contribute. Support exclusions on either the
#' mask or the image are respected. Objects without usable signal retain
#' their ID and area with missing intensities. No calibration is applied.
#'
#' @param image An `sg_image`.
#' @param mask An `sg_mask` in the same frame and plane as `image`.
#' @param channel One channel name or one-based index.
#' @param prob Quantile probability in the closed interval from zero to one.
#' @return A tibble with one row per positive `cell_id`, total pixel `area`,
#'   usable count `n_valid`, intensity `threshold`, selected count `n_upper`
#'   and `upper_mean` in the channel's original units.
#' @seealso [sg_extract_features()]
#' @export
#' @examples
#' img <- new_sg_image(matrix(1:6, 2, 3))
#' msk <- new_sg_mask(matrix(c(1L, 1L, 0L, 3L, 3L, 3L), 2, 3))
#' sg_extract_upper_mean(img, msk)
sg_extract_upper_mean <- function(image, mask, channel = 1L, prob = 0.75) {
  if (!inherits(image, "sg_image") || !inherits(mask, "sg_mask") ||
      !identical(dim(image$pixels)[1:2], dim(mask$labels)) ||
      !identical(image$plane, mask$plane) ||
      !identical(image$origin, mask$origin) ||
      (!is.null(mask$image_id) && !identical(.sg_image_id(image), mask$image_id))) {
    .sg_abort("Image and mask must share a frame and plane.")
  }
  if (!is.numeric(prob) || length(prob) != 1L || !is.finite(prob) ||
      prob < 0 || prob > 1) .sg_abort("Invalid quantile probability.")
  if (is.character(channel) && length(channel) == 1L && !is.na(channel)) {
    channel <- which(image$channels == channel)
  }
  if (length(channel) != 1L) .sg_abort("Select one unambiguous channel.")
  channel <- .sg_whole(channel)
  x <- .extract_channel(image, channel)
  if (!is.null(image$metadata$hsi_valid)) {
    x[!.sg_support(image, channel)] <- NA_real_
  }
  support <- mask$provenance$hsi_valid
  if (!is.null(support)) {
    if (!is.logical(support) || !identical(dim(support), dim(x))) {
      .sg_abort("Invalid mask support.")
    }
    x[is.na(support) | !support] <- NA_real_
  }
  fg <- which(mask$labels > 0L)
  labels <- mask$labels[fg]
  ids <- sort(unique(labels))
  groups <- split(x[fg], factor(labels, levels = ids))
  area <- unname(lengths(groups))
  valid <- upper <- integer(length(ids))
  threshold <- signal <- rep(NA_real_, length(ids))
  for (i in seq_along(ids)) {
    v <- groups[[i]]
    v <- v[is.finite(v)]
    valid[i] <- length(v)
    if (!length(v)) next
    threshold[i] <- stats::quantile(v, prob, names = FALSE, type = 7L)
    top <- v[v >= threshold[i]]
    upper[i] <- length(top)
    signal[i] <- mean(top)
  }
  tibble::tibble(cell_id = ids, area = area, n_valid = valid,
                 threshold = threshold, n_upper = upper, upper_mean = signal)
}
