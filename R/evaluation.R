# Segmentation evaluation metrics

#' Evaluate segmentation quality
#'
#' Computes standard instance segmentation metrics by comparing a predicted
#' mask against a ground truth mask.
#'
#' @param predicted An `sg_mask` object with predicted segmentation.
#' @param ground_truth An `sg_mask` object with ground truth segmentation.
#' @param valid Optional logical evaluation support. Missing and false entries
#'   are excluded along with exclusions attached to either mask. All-excluded
#'   input is rejected. The support attribute records coverage and empty strata.
#' @param metrics Character vector of metrics to compute. One or more of
#'   `"dice"`, `"jaccard"`, `"aji"`, `"panoptic_quality"`, `"ap50"`,
#'   `"ap75"`, `"f1_detection"`. Default is all.
#'
#' @details Instances are matched one-to-one at an intersection-over-union
#'   (IoU) threshold. `"ap50"` and `"ap75"` are the instance-segmentation
#'   average precision used by Cellpose and StarDist at IoU 0.5 and 0.75,
#'   \eqn{TP / (TP + FP + FN)}; `"f1_detection"` is the F1 score of the
#'   matches at IoU 0.5, \eqn{2TP / (2TP + FP + FN)}.
#'
#' @return An `sg_eval` S3 object (a tibble with columns `metric` and `value`)
#'   with a custom print method. Masks must have matching origins and planes
#'   and compatible image identifiers. For instance metrics the `detection`
#'   attribute gives reference and predicted counts on shared support, matches
#'   at IoU >= 0.5 for detection F1 and matches at IoU > 0.5 for panoptic
#'   quality. A pair of empty masks scores one with zero matched objects.
#' @export
#' @examples
#' pred_labels <- matrix(0L, nrow = 20, ncol = 20)
#' pred_labels[3:8, 3:8] <- 1L
#' pred_labels[12:18, 12:18] <- 2L
#' gt_labels <- matrix(0L, nrow = 20, ncol = 20)
#' gt_labels[3:9, 3:9] <- 1L
#' gt_labels[12:17, 12:17] <- 2L
#' pred <- new_sg_mask(pred_labels)
#' gt <- new_sg_mask(gt_labels)
#' result <- sg_evaluate_segmentation(pred, gt)
#' print(result)
sg_evaluate_segmentation <- function(predicted, ground_truth,
                                     metrics = c("dice", "jaccard", "aji",
                                                 "panoptic_quality", "ap50",
                                                 "ap75", "f1_detection"), valid = NULL) {
  if (!inherits(predicted, "sg_mask")) {
    cli::cli_abort("{.arg predicted} must be an {.cls sg_mask} object.")
  }
  if (!inherits(ground_truth, "sg_mask")) {
    cli::cli_abort("{.arg ground_truth} must be an {.cls sg_mask} object.")
  }
  if (!identical(dim(predicted$labels), dim(ground_truth$labels))) {
    cli::cli_abort("Predicted and ground truth masks must have the same dimensions.")
  }
  if (!identical(predicted$origin, ground_truth$origin) ||
      !identical(predicted$plane, ground_truth$plane) ||
      (!is.null(predicted$image_id) && !is.null(ground_truth$image_id) &&
       !identical(predicted$image_id, ground_truth$image_id))) {
    .sg_abort("Masks have incompatible image identities, origins or planes.")
  }
  metrics <- match.arg(metrics,
                       c("dice", "jaccard", "aji", "panoptic_quality",
                         "ap50", "ap75", "f1_detection"),
                       several.ok = TRUE)

  pred_lab <- predicted$labels
  gt_lab <- ground_truth$labels

  support <- matrix(TRUE,nrow(pred_lab),ncol(pred_lab))
  for (v in list(valid,predicted$provenance$hsi_valid,ground_truth$provenance$hsi_valid)) {
    if (is.null(v)) next
    if (!is.logical(v) || !identical(dim(v),dim(support))) .sg_abort("Invalid evaluation support.")
    support <- support & !is.na(v) & v
  }
  if (!any(support)) .sg_abort("No usable evaluation support.")
  pred_lab[!support] <- gt_lab[!support] <- 0L
  results <- tibble::tibble(
    metric = character(0),
    value = numeric(0)
  )

  # Binary masks for pixel-level metrics
  pred_binary <- as.integer(pred_lab > 0L)
  gt_binary <- as.integer(gt_lab > 0L)
  intersection_binary <- sum(pred_binary & gt_binary)
  union_binary <- sum(pred_binary | gt_binary)

  if ("dice" %in% metrics) {
    dice_val <- if (sum(pred_binary) + sum(gt_binary) == 0L) {
      1.0
    } else {
      2 * intersection_binary / (sum(pred_binary) + sum(gt_binary))
    }
    results <- rbind(results, tibble::tibble(metric = "dice", value = dice_val))
  }

  if ("jaccard" %in% metrics) {
    jaccard_val <- if (union_binary == 0L) 1.0 else intersection_binary / union_binary
    results <- rbind(results, tibble::tibble(metric = "jaccard",
                                             value = jaccard_val))
  }

  # Build IoU matrix for instance-level metrics
  pred_ids <- .sg_label_ids(pred_lab)
  gt_ids <- .sg_label_ids(gt_lab)

  iou_matrix <- NULL
  overlap <- NULL
  if (any(c("aji", "panoptic_quality", "ap50", "ap75", "f1_detection") %in% metrics)) {
    if (length(pred_ids) > 0L && length(gt_ids) > 0L) {
      overlap <- .sg_instance_overlap(pred_lab, gt_lab, pred_ids, gt_ids)
      iou_matrix <- overlap$iou
    }
  }

  if ("aji" %in% metrics) {
    aji_val <- .compute_aji(pred_ids, gt_ids, overlap)
    results <- rbind(results, tibble::tibble(metric = "aji", value = aji_val))
  }

  if ("panoptic_quality" %in% metrics) {
    pq_val <- .compute_panoptic_quality(iou_matrix, pred_ids, gt_ids)
    results <- rbind(results, tibble::tibble(metric = "panoptic_quality",
                                             value = pq_val))
  }

  if ("ap50" %in% metrics) {
    ap50_val <- .compute_ap_at_threshold(iou_matrix, pred_ids, gt_ids, 0.5)
    results <- rbind(results, tibble::tibble(metric = "ap50", value = ap50_val))
  }

  if ("ap75" %in% metrics) {
    ap75_val <- .compute_ap_at_threshold(iou_matrix, pred_ids, gt_ids, 0.75)
    results <- rbind(results, tibble::tibble(metric = "ap75", value = ap75_val))
  }

  if ("f1_detection" %in% metrics) {
    f1_val <- .compute_f1_detection(iou_matrix, pred_ids, gt_ids, 0.5)
    results <- rbind(results, tibble::tibble(metric = "f1_detection",
                                             value = f1_val))
  }

  if (any(!metrics %in% c("dice", "jaccard"))) {
    hits <- if (is.null(iou_matrix)) 0L else .sg_detection_hits(iou_matrix, 0.5)
    attr(results, "detection") <- list(
      reference = length(gt_ids), predicted = length(pred_ids),
      matched = hits, missed = length(gt_ids) - hits,
      false_positives = length(pred_ids) - hits,
      matched_strict = sum(iou_matrix > 0.5)
    )
  }
  attr(results, "support") <- list(usable = sum(support), excluded = sum(!support),
    empty_reference = !any(gt_lab > 0L), empty_prediction = !any(pred_lab > 0L))
  class(results) <- c("sg_eval", class(results))

  cli::cli_inform(c("v" = "Computed {nrow(results)} segmentation metric{?s}."))
  results
}

#' @export
print.sg_eval <- function(x, ...) {
  cli::cli_text("{.cls sg_eval} \u2014 Segmentation Evaluation")
  cli::cli_rule()
  for (i in seq_len(nrow(x))) {
    cli::cli_text("{.strong {x$metric[i]}}: {round(x$value[i], 4)}")
  }
  cli::cli_rule()
  invisible(x)
}

# --- Internal metric helpers ---

#' Pixel overlap between every predicted and every ground-truth instance
#'
#' One pass over the pixels instead of one comparison of the whole image per
#' instance pair: `intersection[p, g]` counts the pixels shared by predicted
#' instance `pred_ids[p]` and ground-truth instance `gt_ids[g]`, and
#' IoU = intersection / (area_pred + area_gt - intersection).
#' @noRd
.sg_instance_overlap <- function(pred_lab, gt_lab, pred_ids, gt_ids) {
  n_pred <- length(pred_ids)
  n_gt <- length(gt_ids)
  area_pred <- tabulate(match(pred_lab[pred_lab > 0L], pred_ids), n_pred)
  area_gt <- tabulate(match(gt_lab[gt_lab > 0L], gt_ids), n_gt)

  intersection <- matrix(0, nrow = n_pred, ncol = n_gt)
  both <- which(pred_lab > 0L & gt_lab > 0L)
  if (length(both) > 0L) {
    # Column-major cell index of the (pred, gt) pair, kept as a double so
    # that large instance counts do not overflow.
    cell <- (match(gt_lab[both], gt_ids) - 1) * n_pred +
      match(pred_lab[both], pred_ids)
    pairs <- unique(cell)
    intersection[pairs] <- tabulate(match(cell, pairs), length(pairs))
  }
  union <- outer(area_pred, area_gt, "+") - intersection
  list(
    iou = intersection / union,
    intersection = intersection,
    area_pred = area_pred,
    area_gt = area_gt
  )
}

#' Aggregated Jaccard Index
#' @noRd
.compute_aji <- function(pred_ids, gt_ids, overlap) {
  if (length(gt_ids) == 0L && length(pred_ids) == 0L) return(1.0)
  if (length(gt_ids) == 0L || length(pred_ids) == 0L) return(0.0)

  iou_matrix <- overlap$iou
  numerator <- 0
  denominator <- 0

  matched_pred <- logical(length(pred_ids))

  for (gi in seq_along(gt_ids)) {
    best_pi <- which.max(iou_matrix[, gi])
    if (length(best_pi) > 0L && iou_matrix[best_pi, gi] > 0) {
      inter <- overlap$intersection[best_pi, gi]
      numerator <- numerator + inter
      denominator <- denominator +
        overlap$area_gt[gi] + overlap$area_pred[best_pi] - inter
      matched_pred[best_pi] <- TRUE
    } else {
      denominator <- denominator + overlap$area_gt[gi]
    }
  }

  # Add unmatched predictions to denominator
  denominator <- denominator + sum(overlap$area_pred[!matched_pred])

  if (denominator == 0) return(1.0)
  numerator / denominator
}

#' Panoptic Quality
#' @noRd
.compute_panoptic_quality <- function(iou_matrix, pred_ids, gt_ids) {
  if (length(gt_ids) == 0L && length(pred_ids) == 0L) return(1.0)
  if (is.null(iou_matrix) || length(gt_ids) == 0L || length(pred_ids) == 0L) {
    return(0.0)
  }

  tp <- 0L
  sum_iou <- 0
  matched_pred <- logical(length(pred_ids))
  matched_gt <- logical(length(gt_ids))

  for (gi in seq_along(gt_ids)) {
    best_pi <- which.max(iou_matrix[, gi])
    if (length(best_pi) > 0L && iou_matrix[best_pi, gi] > 0.5) {
      if (!matched_pred[best_pi]) {
        tp <- tp + 1L
        sum_iou <- sum_iou + iou_matrix[best_pi, gi]
        matched_pred[best_pi] <- TRUE
        matched_gt[gi] <- TRUE
      }
    }
  }

  fp <- sum(!matched_pred)
  fn <- sum(!matched_gt)

  sq <- if (tp > 0L) sum_iou / tp else 0
  rq <- if (tp + 0.5 * fp + 0.5 * fn > 0) tp / (tp + 0.5 * fp + 0.5 * fn) else 0
  sq * rq
}

#' One-to-one matches for detection thresholds of at least one half
#' @noRd
.sg_detection_hits <- function(iou_matrix, threshold) {
  # At or above one half, an ambiguous pair can only be an exact split or
  # merge into equal halves. Taking either half yields the same count.
  matched_gt <- logical(ncol(iou_matrix))
  for (pi in seq_len(nrow(iou_matrix))) {
    best_gi <- which.max(iou_matrix[pi, ])
    if (iou_matrix[pi, best_gi] >= threshold) matched_gt[best_gi] <- TRUE
  }
  sum(matched_gt)
}

#' Average Precision at IoU threshold
#' @noRd
.compute_ap_at_threshold <- function(iou_matrix, pred_ids, gt_ids, threshold) {
  if (length(gt_ids) == 0L && length(pred_ids) == 0L) return(1.0)
  if (is.null(iou_matrix) || length(gt_ids) == 0L || length(pred_ids) == 0L) {
    return(0.0)
  }

  tp <- .sg_detection_hits(iou_matrix, threshold)
  fp <- length(pred_ids) - tp
  fn <- length(gt_ids) - tp

  # Instance-segmentation AP at one IoU threshold, as reported by Cellpose
  # and StarDist: TP / (TP + FP + FN).
  if (tp + fp + fn > 0L) tp / (tp + fp + fn) else 0
}

#' F1 detection score
#' @noRd
.compute_f1_detection <- function(iou_matrix, pred_ids, gt_ids, threshold) {
  if (length(gt_ids) == 0L && length(pred_ids) == 0L) return(1.0)
  if (is.null(iou_matrix) || length(gt_ids) == 0L || length(pred_ids) == 0L) {
    return(0.0)
  }

  tp <- .sg_detection_hits(iou_matrix, threshold)
  fp <- length(pred_ids) - tp
  fn <- length(gt_ids) - tp

  precision <- if (tp + fp > 0L) tp / (tp + fp) else 0
  recall <- if (tp + fn > 0L) tp / (tp + fn) else 0

  if (precision + recall > 0) {
    2 * precision * recall / (precision + recall)
  } else {
    0
  }
}
