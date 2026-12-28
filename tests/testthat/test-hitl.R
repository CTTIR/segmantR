hitl_frame <- function(i, id = paste0("field-", i), digest = NULL, height = 32L) {
  grid <- matrix(seq_len(height * 48L), nrow = height)
  pixels <- array(c(grid + i, 10000 + i * 100 + grid), c(height, 48L, 2L))
  image <- new_sg_image(
    pixels, channels = c("Context", "Nuclei"), id = id, source_digest = digest,
    plane = list(z = 2L), origin = list(x = 12, y = 16, downsample = 2)
  )
  labels <- matrix(0L, height, 48L)
  labels[2:5, 3:6] <- 70000L
  labels[10:13, 11:15] <- .Machine$integer.max
  mask <- new_sg_mask(labels, image_id = image$id, origin = image$origin,
                      plane = image$plane)
  list(image = image, mask = sg_review_mask(mask, reviewer = "Reviewer"))
}

hitl_append <- function(pairs, frame, subject, split, channel = 2L) {
  sg_hitl_add(pairs, frame$image, frame$mask, subject, split, channel = channel)
}

test_that("a Masque return must be explicitly reviewed in R before collection", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  frame <- hitl_frame(1)
  path <- withr::local_tempfile(fileext = ".masque")
  sg_export_masque(frame$image, frame$mask, path, channels = 2L)
  back <- sg_import_masque(path, frame$image, frame$mask)
  expect_true(back$reviewed_on_device)
  expect_identical(sg_mask_status(back$mask)$status, "staged")
  expect_error(hitl_append(list(), back, "A", "train"), class = "sg_error")

  revision <- sg_mask_revision(back$mask)
  back$mask <- sg_review_mask(back$mask, reviewer = "Second reviewer",
                              expected_revision = revision)
  pairs <- hitl_append(list(), back, "A", "train")
  expect_length(pairs, 1L)
  expect_identical(pairs[[1L]]$image, frame$image)
  expect_identical(pairs[[1L]]$mask, back$mask)
  expect_identical(pairs[[1L]]$annotation_revision, revision)
  expect_identical(pairs[[1L]]$split, "train")
  expect_identical(pairs[[1L]]$subject_id, "A")
  back$image$pixels[1L, 1L, 1L] <- 0
  expect_error(hitl_append(list(), back, "A", "train"), class = "sg_conflict_error")
})

test_that("collection requires a consistent non-empty instance mask in its frame", {
  frame <- hitl_frame(1)
  img <- frame$image
  labels <- frame$mask$labels
  reviewed <- function(x = labels, id = img$id, origin = img$origin,
                       plane = img$plane, type = "instance") {
    sg_review_mask(new_sg_mask(x, image_id = id, origin = origin, plane = plane,
                               mask_type = type), reviewer = "Reviewer")
  }
  stale <- frame$mask
  stale$labels[2L, 3L] <- 0L
  for (bad in list(
    stale, reviewed(matrix(0L, 32L, 48L)), reviewed(type = "labelled"),
    reviewed(id = "different"), reviewed(origin = list(x = 1)),
    reviewed(plane = list(z = 3L)), reviewed(t(labels))
  )) {
    expect_error(sg_hitl_add(list(), img, bad, "A", "train"), class = "sg_error")
  }
  expect_error(hitl_append(list(), frame, " ", "train"), class = "sg_error")
  expect_error(hitl_append(list(), frame, "A", "unknown"), class = "sg_error")
  expect_error(hitl_append(list(), frame, "A", "train", 3L), class = "sg_error")
  frame$image$channels <- c("Nuclei", "Nuclei")
  expect_error(hitl_append(list(), frame, "A", "train"), class = "sg_error")
})

test_that("fixed splits survive additions and tiles retain the selected channel and IDs", {
  validation <- hitl_frame(1)
  train <- hitl_frame(2)
  pairs <- hitl_append(list(), validation, "A", "validation")
  pairs <- hitl_append(pairs, train, "B", "train")
  data <- sg_hitl_prepare(pairs, tile_size = 32L)
  expect_s3_class(data, "sg_training_set")
  expect_true(sg_validate_training_manifest(data)$ok)
  expect_identical(unname(unlist(data$manifest$channels)), "Nuclei")
  expect_equal(length(data$tiles), 2L)
  tile <- Filter(function(t) t$split == "train", data$tiles)[[1L]]
  expect_equal(drop(tile$image), train$image$pixels[, 1:32, 2L])
  expect_identical(sort(unique(c(tile$labels))), 0:2)
  record <- Filter(function(t) !t$excluded && t$split == "train",
                   data$manifest$tiles)[[1L]]
  ids <- vapply(record$objects, function(x) x$object_id, "")
  expect_setequal(ids, sg_mask_legend(train$mask)$object_id)
  expect_identical(pairs[[2L]]$mask$labels, train$mask$labels)

  reordered <- hitl_frame(3)
  reordered$image$pixels <- reordered$image$pixels[, , 2:1]
  reordered$image$channels <- rev(reordered$image$channels)
  expect_error(hitl_append(pairs, reordered, "B", "train"), class = "sg_error")
  pairs <- hitl_append(pairs, reordered, "B", "train", channel = 1L)
  pairs <- hitl_append(pairs, hitl_frame(4), "C", "test")
  path <- file.path(withr::local_tempdir(), "tiles")
  file <- withr::local_tempfile(fileext = ".rds")
  saveRDS(pairs, file)
  saved <- sg_hitl_prepare(readRDS(file), tile_size = 32L, destination = path)
  expect_true(sg_validate_training_manifest(path)$ok)
  groups <- saved$manifest$split$groups
  expect_identical(unname(unlist(groups$validation)), "A")
  expect_identical(unname(unlist(groups$train)), "B")
  expect_identical(unname(unlist(groups$test)), "C")
  expect_equal(saved$manifest$split$tile_counts$train, 2)
})

test_that("subject, source, image and pixel reuse cannot leak across splits", {
  digest <- paste0("sha256:", strrep("a", 64L))
  pairs <- hitl_append(list(), hitl_frame(1, digest = digest), "A", "train")
  reject <- function(frame, subject = "B") {
    sg_hitl_prepare(hitl_append(pairs, frame, subject, "validation"), 32L)
  }
  expect_error(reject(hitl_frame(2), "A"), class = "sg_error")
  expect_error(reject(hitl_frame(2, digest = digest)), class = "sg_error")
  expect_error(reject(hitl_frame(2, id = "field-1")), class = "sg_error")
  duplicate <- hitl_frame(1, id = "different")
  duplicate$image$pixels[, , 1L] <- 0
  expect_error(reject(duplicate), class = "sg_error")
  expect_error(hitl_append(pairs, duplicate, "A", "train"), class = "sg_error")
})

test_that("preparation detects edits made after collection", {
  pairs <- hitl_append(list(), hitl_frame(1), "A", "train")
  pairs <- hitl_append(pairs, hitl_frame(2), "B", "validation")
  changed <- pairs
  changed[[1L]]$image$pixels[1L, 1L, 2L] <- 0
  expect_error(sg_hitl_prepare(changed, 32L), class = "sg_error")
  changed <- pairs
  changed[[1L]]$mask$labels[2L, 3L] <- 0L
  expect_error(sg_hitl_prepare(changed, 32L), class = "sg_error")
  changed <- pairs
  changed[[1L]]$subject_id <- "other"
  expect_error(sg_hitl_prepare(changed, 32L), class = "sg_error")
})

test_that("both fitting splits need full tiles on a valid StarDist grid", {
  train <- hitl_append(list(), hitl_frame(1), "A", "train")
  valid <- hitl_append(list(), hitl_frame(2), "B", "validation")
  expect_error(sg_hitl_prepare(train, 32L), class = "sg_error")
  expect_error(sg_hitl_prepare(valid, 32L), class = "sg_error")
  small <- hitl_append(train, hitl_frame(3, height = 16L), "C", "validation")
  expect_error(sg_hitl_prepare(small, 32L), class = "sg_error")
  both <- hitl_append(train, hitl_frame(2), "B", "validation")
  for (size in list(8L, 24L, 16.5, NA_integer_)) {
    expect_error(sg_hitl_prepare(both, size), class = "sg_error")
  }
})

test_that("matching crops and incompatible spectral bands are detected", {
  a <- hitl_frame(1)
  b <- hitl_frame(2)
  pairs <- hitl_append(list(), a, "A", "train")
  b$image$pixels[, 1:32, 2] <- a$image$pixels[, 1:32, 2]
  mixed <- hitl_append(pairs, b, "B", "validation")
  path <- file.path(withr::local_tempdir(), "tiles")
  err <- expect_error(sg_hitl_prepare(mixed, 32L, path), class = "sg_error")
  expect_identical(err$code, "SPLIT_LEAKAGE")
  expect_false(file.exists(path))
  b <- hitl_frame(2)
  b$image$bands <- .sg_check_bands(data.frame(fwhm_nm = c(10, 10)), 2L,
                                    b$image$channels)
  expect_error(hitl_append(pairs, b, "B", "validation"), class = "sg_error")
})

test_that("a reviewed correction replaces exactly one revision without moving subjects", {
  a <- hitl_frame(1)
  other <- hitl_frame(2)
  pairs <- hitl_append(list(), a, "A", "validation")
  pairs <- hitl_append(pairs, other, "B", "train")
  prev <- pairs[[1L]]$annotation_revision
  new <- a$mask
  new$labels[2, 3] <- 0L
  replace <- function(image = a$image, mask = new, expected = prev) {
    sg_hitl_replace(pairs, image, mask, expected)
  }
  expect_error(replace(), class = "sg_conflict_error")
  new <- sg_review_mask(new, expected_revision = sg_mask_revision(new))
  expect_error(replace(expected = "stale"), class = "sg_conflict_error")
  changed <- a$image
  changed$pixels[1] <- 90
  expect_error(replace(image = changed), class = "sg_conflict_error")
  next_pairs <- replace()
  expect_length(next_pairs, 2L)
  expect_identical(next_pairs[[2L]], pairs[[2L]])
  stable <- c("split", "subject_id", "channel", "input_digest")
  expect_identical(next_pairs[[1L]][stable], pairs[[1L]][stable])
  expect_identical(next_pairs[[1L]]$annotation_revision, sg_mask_revision(new))
  expect_identical(next_pairs[[1L]]$previous_revisions, prev)
  expect_identical(pairs[[1L]]$mask, a$mask)
  expect_error(sg_hitl_replace(next_pairs, a$image, a$mask, prev),
               class = "sg_conflict_error")
  expect_identical(sg_hitl_replace(next_pairs, a$image, new, sg_mask_revision(new)),
                   next_pairs)
  expect_true(sg_validate_training_manifest(sg_hitl_prepare(next_pairs, 32L))$ok)
})

test_that("the model channel and original source survive tablet corrections", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  frame <- hitl_frame(1)
  frame$mask$provenance$hitl <- list(
    source_image = .sg_masque_image_key(frame$image), channel = "Nuclei"
  )
  expect_error(hitl_append(list(), frame, "A", "train", 1L), class = "sg_error")
  path <- withr::local_tempfile(fileext = ".masque")
  sg_export_masque(frame$image, frame$mask, path, channels = 2L)
  back <- sg_import_masque(path, frame$image, frame$mask)
  expect_identical(back$mask$provenance$masque$channels, 2L)
  back$mask <- sg_review_mask(back$mask, expected_revision = sg_mask_revision(back$mask))
  expect_error(hitl_append(list(), back, "A", "train", 1L), class = "sg_error")
  expect_length(hitl_append(list(), back, "A", "train", 2L), 1L)
  back$image$pixels[1] <- back$image$pixels[1] + 1
  changed <- withr::local_tempfile(fileext = ".masque")
  expect_error(sg_export_masque(back$image, back$mask, changed, channels = 2L),
               class = "sg_conflict_error")
  expect_false(file.exists(changed))
  # Replacing one binding must not hide an older, conflicting model binding.
  back$mask$provenance$masque$source_image <- .sg_masque_image_key(back$image)
  expect_error(hitl_append(list(), back, "A", "train"), class = "sg_conflict_error")
})

test_that("partial calibration and a silent change of band are rejected early", {
  f <- hitl_frame(1)
  f$image$resolution <- list(x_um = 0.2)
  expect_error(hitl_append(list(), f, "A", "train"), class = "sg_error")
  f <- hitl_frame(1)
  other <- hitl_frame(2)
  b <- .sg_check_bands(data.frame(fwhm_nm = c(10, 10), name = c("c1", "c2")),
                       2L, f$image$channels)
  f$image$bands <- other$image$bands <- b
  other$image$bands$name[2] <- "other"
  pairs <- hitl_append(list(), f, "A", "train")
  expect_error(hitl_append(pairs, other, "B", "validation"), class = "sg_error")
})

test_that("full verification covers held-out pixels and non-integral slide scales", {
  pairs <- list()
  for (i in seq_len(3L)) {
    f <- hitl_frame(i)
    f$image$origin <- f$mask$origin <- list(x = 244.1, y = 132.4, downsample = 1.3)
    pairs <- hitl_append(pairs, f, paste0("S", i), c("train", "validation", "test")[i])
  }
  ts <- sg_hitl_prepare(pairs, 16L)
  expect_true(sg_validate_training_manifest(ts)$ok)
  id <- which(vapply(ts$tiles, function(t) t$split == "test", logical(1)))[1]
  edited <- ts
  edited$tiles[[id]]$image[1] <- -57
  expect_error(sg_validate_training_manifest(edited), class = "sg_integrity_error")
  expect_true(sg_validate_training_manifest(edited, check_files = FALSE)$ok)
  ts$tiles[[id]] <- NULL
  expect_false(sg_validate_training_manifest(ts, error = FALSE)$ok)
})
