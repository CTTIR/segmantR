spectral_fixture <- function() {
  d <- c(2L,3L,2L,2L)
  list(values = array(seq_len(prod(d)), d), valid = array(TRUE,d),
       spatial = array(TRUE,d[c(1,2,4)]), band_valid = matrix(TRUE,2,2),
       quality = array(NA_integer_,d[c(1,2,4)]),
       frames = data.frame(frame_id = c("f1","f2"), slot = c(1L,46L),
         sequence_id = "s", acquisition_id = "a", time = c(0,2),
         capture_tick = c("5000","7000"), clock_id = "A", segment = 1L,
         timing_quality = "ordered"),
       bands = data.frame(native_index = c(18,41), wavelength = c(540,670)),
       geometry = list(origin = c(3,5), transform = diag(3)),
       quantity = list(domain = "reflectance", unit = "fraction", gain = 1,
                       offset = 0, applied = TRUE),
       provenance = list(source_sha256 = strrep("a",64), interpretation = "v1",
                        product = "stored"))
}
test_that("a checked crop retains native channels and source identity", {
  b <- spectral_fixture()
  a <- sg_from_hsi_block(b,46,c(2,1))
  expect_equal(a$plane$t,45L)
  expect_equal(a$bands$native_index,c(41,18))
  expect_equal(a$pixels[,,1],b$values[,,2,2])
  expect_error(sg_from_hsi_block(b,46,1.9),"whole")
  expect_error(sg_select_channel(a,1.9),"whole")
  expect_error(sg_from_hsi_block(b,2),"known slot")
  crop <- a[1:2,2:3]
  expect_identical(dim(crop$metadata$hsi_valid),c(2L,2L,2L))
  expect_equal(crop$metadata$hsi_geometry$origin,c(4,5))
})
test_that("excluded samples never contribute to proposals or scores", {
  b <- spectral_fixture()
  b$values[1,2,2,1] <- 0
  b$valid[2,3,1,1] <- FALSE
  a <- sg_from_hsi_block(b,1)
  z <- sg_select_channel(a,band_operation="ratio",band_a_nm=540,band_b_nm=670)
  expect_equal(sum(is.na(z$pixels)),2)
  mask <- suppressMessages(sg_segment_threshold(z,min_area=1L,
                        morphology=list(open=0L,fill_holes=FALSE)))
  rec <- sg_instance_proposals(mask,z)
  expect_identical(rec$labels,mask$labels)
  expect_identical(rec$status,"staged")
  expect_equal(sum(rec$valid),4)
  expect_error(sg_instance_proposals(mask,a),"does not match")
  expect_error(sg_evaluate_segmentation(mask,mask,valid=matrix(FALSE,2,3)),"No usable")
  ev <- suppressMessages(sg_evaluate_segmentation(mask,mask))
  expect_equal(attr(ev,"support")$excluded,2)
})


native_fixture <- function(b) {
  b$provenance$policy <- "native"
  b$provenance$support <- list(scope = "native", calibrated = FALSE,
                               rule = "native-v1")
  b$frames$support_scope <- "native"
  b$quantity <- list(domain = "unknown", unit = "native", gain = NA_real_,
                     offset = NA_real_, applied = FALSE)
  f <- b$frames
  b$provenance$support_digest <- digest::digest(list(
    b$provenance$product, f$support_reason, f$frame_flags, f$slot, f$time,
    b$quality, b$valid, b$spatial, b$band_valid
  ), algo = "sha256", serializeVersion = 2L)
  b
}

test_that("native support permits descriptive proposals without physical ratios", {
  b <- spectral_fixture()
  b$frames$frame_flags <- c(0L, 80L)
  b$frames$support_scope <- "native"
  b$frames$support_reason <- "conditional"
  b$provenance$policy <- "native"
  b$provenance$support <- list(scope = "native", calibrated = FALSE)
  expect_error(sg_from_hsi_block(b, 46), "native")
  b$quality[1, 1, 2] <- 24L
  b$valid[1, 1, , 2] <- FALSE
  b$valid[2, 1, , 2] <- NA
  b <- native_fixture(b)
  changed <- b
  changed$valid[1, 1, 1, 2] <- TRUE
  expect_error(sg_from_hsi_block(changed, 46), "native")
  a <- sg_from_hsi_block(b, 46)
  expect_error(sg_select_channel(a, band_operation = "ratio",
    band_a_nm = 540, band_b_nm = 670), "semantics")
  z <- sg_select_channel(a, 1)
  mask <- suppressMessages(sg_segment_threshold(z, min_area = 1L,
    morphology = list(open = 0L, fill_holes = FALSE)))
  rec <- sg_instance_proposals(mask, z)
  expect_identical(rec$quantity, b$quantity)
  expect_identical(rec$provenance$spectral, b$provenance)
  expect_identical(rec$frame$frame_flags, 80L)
  expect_identical(rec$quality, b$quality[, , 2])
  expect_true(is.na(rec$support[2, 1]))
  expect_false(rec$support[1, 1])
  expect_equal(sum(rec$valid), 4)
})

test_that("a crop and proposal keep the original quality plane", {
  b <- spectral_fixture()
  b$stored_quality <- array(0L, dim(b$quality))
  b$stored_quality[1, 2, 2] <- 24L
  a <- sg_from_hsi_block(b, 46)
  expect_identical(a[1:2, 2:3]$metadata$hsi_stored_quality, b$stored_quality[, 2:3, 2])
  z <- sg_select_channel(a, 1)
  mask <- suppressMessages(sg_segment_threshold(z, min_area = 1L,
    morphology = list(open = 0L, fill_holes = FALSE)))
  rec <- sg_instance_proposals(mask, z)
  expect_false(rec$valid[1, 2])
  expect_identical(rec$stored_quality, b$stored_quality[, , 2])
})

test_that("reference uncertainty follows verified samples only", {
  b <- spectral_fixture()
  u <- array(seq_along(b$values) / 100, dim(b$values))
  b$uncertainty <- u
  b$provenance$calibration <- list(id = "test")
  b$frames$calibration_id <- "test"
  b$frames$frame_flags <- NA_integer_
  local_mocked_bindings(
    .sg_reference_validator = function() function(x) identical(x, b)
  )
  z <- sg_from_hsi_block(b, 46, c(2, 1))
  expect_identical(z$metadata$hsi_uncertainty, u[,,2:1,2])
  expect_identical(z[,2:3]$metadata$hsi_uncertainty, u[,2:3,2:1,2])
  expect_identical(sg_select_channel(z, 1)$metadata$hsi_uncertainty, u[,,2,2])
  a <- sg_select_channel(z, band_operation = "ratio", band_a_nm = 540, band_b_nm = 670)
  expect_null(a$metadata$hsi_uncertainty)
  expect_true(is.na(z$metadata$hsi_frame$frame_flags))
  a <- b
  a$uncertainty[1] <- 42
  expect_error(sg_from_hsi_block(a, 46), "calibration")
  a <- spectral_fixture()
  a$frames$calibration_id <- "partial"
  expect_error(sg_from_hsi_block(a, 46), "calibration")
  a <- spectral_fixture()
  a$provenance$calibration <- list()
  expect_error(sg_from_hsi_block(a, 46), "calibration")
  a <- spectral_fixture()
  a$uncertainty <- u
  expect_error(sg_from_hsi_block(a, 46), "calibration")
})

test_that("a spectral mask cannot move to another acquisition or changed plane", {
  x <- sg_from_hsi_block(spectral_fixture(), 46)
  mask <- suppressMessages(sg_segment_threshold(x, min_area = 1L,
    morphology = list(open = 0L, fill_holes = FALSE)))
  expect_identical(sg_instance_proposals(mask, x)$slot, 46L)
  other <- spectral_fixture()
  other$provenance$source_sha256 <- strrep("b", 64)
  expect_error(sg_instance_proposals(mask, sg_from_hsi_block(other, 46)))
  changed <- x
  changed$pixels[1] <- 0
  expect_error(sg_instance_proposals(mask, changed))
  changed <- x
  changed$metadata$hsi_frame$slot <- 47L
  expect_error(sg_instance_proposals(mask, changed))
  changed <- x
  changed$metadata$hsi_valid[1] <- NA
  expect_error(sg_instance_proposals(mask, changed))
  changed <- x
  changed$metadata$hsi_quality[1] <- 24L
  expect_error(sg_instance_proposals(mask, changed))
  mask$model_info$channel <- 2L
  expect_error(sg_instance_proposals(mask, x))
})

test_that("watershed respects support through seeds, flooding and expansion", {
  b <- spectral_fixture()
  d <- c(7L, 10L, 2L, 2L)
  b$values <- array(0, d)
  b$values[3:5, 2:3, 1, 2] <- 15
  b$values[, 5, 1, 2] <- 1e5
  b$spatial <- array(TRUE, d[c(1, 2, 4)])
  b$quality <- array(NA_integer_, dim(b$spatial))
  b$valid <- array(TRUE, d)
  b$valid[, 5, 2, 2] <- NA
  b$valid[3, 2, 1, 2] <- FALSE
  a <- sg_from_hsi_block(b, 46)
  for (method in c("dilation", "voronoi")) {
    mask <- suppressMessages(sg_segment_watershed(
      a, channel = 1L, membrane_channel = 2L, expand_method = method,
      expand_pixels = 7L
    ))
    expect_true(all(mask$labels[, 5:10] == 0L))
    expect_equal(mask$labels[3, 2], 0L)
    expect_gt(mask$labels[4, 3], 0L)
    rec <- sg_instance_proposals(mask, a, 46)
    expect_equal(rec$frame_id, "f2")
    expect_true(all(is.na(rec$support[, 5])))
    expect_false(rec$support[3, 2])
    expect_equal(sum(rec$valid), 62)
    score <- suppressMessages(sg_evaluate_segmentation(mask, mask))
    expect_equal(attr(score, "support")$excluded, 8)
  }
  expect_error(sg_segment_watershed(a, channel = 1.9))
  expect_error(sg_segment_watershed(a, membrane_channel = 1.9))
  a$metadata$hsi_valid[] <- FALSE
  expect_error(sg_segment_watershed(a), "usable")
})

test_that("a portable observation receipt is verified before any selection", {
  b <- spectral_fixture()
  b$provenance$observation_sha256 <- strrep("d", 64)
  local_mocked_bindings(
    .sg_observation_validator = function() function(x) identical(x, b)
  )
  expect_equal(sg_from_hsi_block(b, 46, 1)$plane$t, 45L)
  changed <- b
  changed$values[1] <- 10
  expect_error(sg_from_hsi_block(changed, 46, 1), "observation")
  changed <- b
  changed$geometry$origin[1] <- 99
  expect_error(sg_from_hsi_block(changed, 46, 1), "observation")
  changed <- b
  changed$bands$wavelength[2] <- 500
  expect_error(sg_from_hsi_block(changed, 46, 1), "observation")
  expect_equal(sg_from_hsi_block(spectral_fixture(), 46, 1)$plane$t, 45L)
})

.temporal_masks <- function(b, channel = 1L, min_area = 1L) {
  lapply(b$frames$slot, function(slot) {
    suppressMessages(sg_segment_threshold(
      sg_from_hsi_block(b, slot), channel = channel, min_area = min_area,
      morphology = list(open = 0L, fill_holes = FALSE)
    ))
  })
}

test_that("temporal agreement uses common support and bound masks", {
  b <- spectral_fixture()
  b$frames$slot <- 1:2
  b$valid[1, 1, 1, 1] <- FALSE
  b$valid[1, 2, 1, 2] <- NA
  m <- .temporal_masks(b)
  z <- sg_temporal_consistency(b, m, min_coverage = 0.6)
  expect_equal(z$status, "ok")
  expect_equal(z$common, 4)
  expect_equal(z$unknown, 1)
  expect_equal(z$excluded, 1)
  expect_equal(z$coverage, 4 / 6)
  ok <- b$valid[, , 1, 1] & b$valid[, , 1, 2]
  ok[is.na(ok)] <- FALSE
  a <- m[[1]]$labels[ok] > 0
  c2 <- m[[2]]$labels[ok] > 0
  expect_equal(z$dice, 2 * sum(a & c2) / (sum(a) + sum(c2)))
  expect_equal(z$jaccard, sum(a & c2) / sum(a | c2))
  expect_equal(z$changed_fraction, mean(a != c2))
  expect_equal(z$elapsed, 2)
  expect_equal(sg_temporal_consistency(b, m, 0.8)$status, "low_support")
  expect_equal(sg_temporal_consistency(b, m, 0.5, 1)$status, "interval")
  expect_error(sg_temporal_consistency(b, rev(m)), "match")
  expect_error(sg_temporal_consistency(b, m[1]), "one mask")
  other <- .temporal_masks(b, 2L)
  expect_error(sg_temporal_consistency(b, c(m[1], other[2])), "settings")
  b$values[1] <- 40
  expect_error(sg_temporal_consistency(b, m), "unbound|match")
})

test_that("gaps, clock changes and empty foreground never score agreement", {
  b <- spectral_fixture()
  check <- function(b, status, masks = .temporal_masks(b)) {
    z <- sg_temporal_consistency(b, masks, min_coverage = 0)
    expect_equal(z$status, status)
    expect_true(all(is.na(c(z$dice, z$jaccard, z$changed_fraction))))
  }
  check(b, "gap")
  b$frames$slot <- 1:2
  check(b, "empty", .temporal_masks(b, min_area = 20L))
  check(b, "missing_mask", list(NULL, NULL))
  for (name in c("acquisition_id", "sequence_id", "clock_id")) {
    changed <- b
    changed$frames[[name]][2] <- "other"
    check(changed, "boundary")
  }
  changed <- b
  changed$frames$segment <- Inf
  check(changed, "boundary")
  changed <- b
  changed$frames$break_before <- TRUE
  check(changed, "boundary")
  changed <- b
  changed$frames$state <- c("present", "missing")
  check(changed, "unavailable")
  changed <- b
  changed$frames$time[2] <- 0
  check(changed, "timing")
  changed$frames$time[2] <- 3
  changed$frames$timing_quality[2] <- "missing"
  check(changed, "timing")
  b$valid[1, , 1, 1] <- FALSE
  b$valid[2, , 1, 2] <- FALSE
  check(b, "no_support")
  expect_error(sg_temporal_consistency(b, list(NULL, NULL), -1), "coverage")
})
