masque_test_path <- function(env = parent.frame()) {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  withr::local_tempfile(fileext = ".masque", .local_envir = env)
}

masque_fixture <- function() {
  image <- new_sg_image(
    matrix(seq_len(24) / 255, 4L, 6L), id = "field",
    resolution = list(x_um = 0.4, y_um = 0.7),
    origin = list(x = 121, y = 41, downsample = 2),
    plane = list(z = 1L, t = 2L)
  )
  labels <- matrix(0L, 4L, 6L)
  labels[1:2, 1:2] <- 301L
  labels[2:3, 5L] <- 70000L
  legend <- data.frame(
    label = c(301L, 70000L), object_id = c("first", "second"),
    class = c("A", "B"), name = c("West", "East"), score = c(12L, 42L)
  )
  mask <- new_sg_mask(labels, image_id = image$id, legend = legend,
                      plane = image$plane, origin = image$origin)
  list(image = image, mask = mask)
}

# Only archives created in these tests are unpacked. Repacking refreshes the
# ZIP checksums, so the reader must also check the manifest and image binding.
masque_repack <- function(path, labels = NULL, snapshot = NULL, edit = NULL) {
  result <- masque_test_path(parent.frame())
  root <- withr::local_tempdir()
  utils::unzip(path, exdir = root)
  json <- file.path(root, "manifest.json")
  meta <- jsonlite::read_json(json)
  put <- function(x, file) {
    bytes <- writeBin(as.vector(t(x)), raw(), size = 4L, endian = "little")
    writeBin(bytes, file.path(root, file))
    digest::digest(bytes, "sha256", serialize = FALSE)
  }
  if (!is.null(labels)) {
    meta$labels_sha256 <- put(labels, "labels.bin")
    meta$next_id <- max(meta$next_id, max(labels) + 1)
  }
  if (!is.null(snapshot)) {
    meta$reviewed <- FALSE
    meta$reviewed_sha256 <- put(snapshot, "reviewed.bin")
    meta$next_id <- max(meta$next_id, max(snapshot) + 1)
  }
  if (!is.null(edit)) meta <- edit(meta, root)
  jsonlite::write_json(meta, json, auto_unbox = TRUE, digits = NA)
  zip::zipr(result, list.files(root), root = root)
  result
}

test_that("Masque stores rows from the top left and honours RGB channel order", {
  path <- masque_test_path()
  pixels <- array(seq_len(24) / 255, c(2L, 4L, 3L))
  image <- new_sg_image(pixels, metadata = list(note = "local-only"))
  ids <- c(1L, 1L, 0L, 2L, 3L, 0L, 2L, 2L)
  mask <- new_sg_mask(matrix(ids, nrow = 2L, byrow = TRUE))
  rgb <- c(3L, 1L, 2L)
  exported <- withVisible(sg_export_masque(image, mask, path, name = "Field 1",
                                            channels = rgb))
  expect_identical(exported$value, path)
  expect_false(exported$visible)

  root <- withr::local_tempdir()
  utils::unzip(path, exdir = root)
  expect_setequal(list.files(root), c("manifest.json", "labels.bin", "image.png"))
  meta <- jsonlite::read_json(file.path(root, "manifest.json"))
  expect_identical(meta$format, "etabli-masque-v1")
  expect_equal(c(meta$width, meta$height), c(4, 2))
  expect_identical(unlist(meta$source$channels), rgb)
  expect_false(grepl("local-only", jsonlite::toJSON(meta), fixed = TRUE))
  expect_equal(png::readPNG(file.path(root, "image.png")), pixels[, , rgb])
  values <- readBin(file.path(root, "labels.bin"), "integer",
                    n = 9L, size = 4L, endian = "little")
  expect_identical(values, ids)

  back <- sg_import_masque(path, image, mask)
  expect_identical(back$name, "Field 1")
  expect_identical(back$image, image)
  expect_identical(back$mask$labels, mask$labels)
  expect_identical(sg_mask_revision(back$mask), sg_mask_revision(mask))
  expect_identical(sg_mask_status(back$mask)$status, "staged")
  expect_false(back$reviewed_on_device)
  expect_null(back$snapshot)
})

test_that("constant integer intensities yield a finite, uniform preview", {
  path <- masque_test_path()
  image <- new_sg_image(matrix(255L, 3L, 5L))
  sg_export_masque(image, path = path)
  root <- withr::local_tempdir()
  utils::unzip(path, files = "image.png", exdir = root)
  preview <- png::readPNG(file.path(root, "image.png"))
  expect_identical(dim(preview), c(3L, 5L))
  expect_true(all(is.finite(preview)))
  expect_length(unique(as.vector(preview)), 1L)
  expect_identical(sg_import_masque(path, image)$image$pixels, image$pixels)
})

test_that("image-only exports start blank and accept the largest supported label", {
  path <- masque_test_path()
  image <- masque_fixture()$image
  sg_export_masque(image, path = path)
  blank <- sg_import_masque(path, image)
  expect_identical(blank$mask$labels, matrix(0L, 4L, 6L))
  expect_identical(blank$mask$plane, image$plane)
  expect_identical(blank$mask$origin, image$origin)
  expect_identical(blank$name, "Segmentation")
  labels <- blank$mask$labels
  labels[4L, 6L] <- .Machine$integer.max
  changed <- masque_repack(path, labels)
  candidate <- sg_import_masque(changed, image)$mask
  expect_identical(candidate$labels, labels)
  expect_identical(sg_mask_legend(candidate)$label, .Machine$integer.max)
  expect_identical(sg_mask_status(candidate)$status, "staged")
})

test_that("edits preserve surviving object IDs and keep reviews separate", {
  path <- masque_test_path()
  fx <- masque_fixture()
  fx$mask$provenance$run <- "baseline"
  parent <- sg_review_mask(fx$mask, reviewer = "Reviewer")
  sg_export_masque(fx$image, parent, path)
  before <- sg_import_masque(path, fx$image, parent)
  expect_true(before$reviewed_on_device)
  expect_null(before$snapshot)
  expect_identical(sg_mask_status(before$mask)$status, "staged")

  labels <- parent$labels
  labels[labels == 301L] <- 0L
  labels[1L, 5L] <- 70000L
  labels[4L, 2:3] <- 70001L
  snapshot <- parent$labels
  snapshot[4L, 3L] <- 70001L
  path <- masque_repack(path, labels, snapshot = snapshot)
  result <- sg_import_masque(path, fx$image, parent)
  expect_false(result$reviewed_on_device)
  expect_identical(result$mask$labels, labels)
  expect_identical(result$snapshot$labels, snapshot)
  prior <- sg_mask_legend(result$snapshot)
  expect_identical(prior[1:2, ], parent$legend)
  expect_true(result$snapshot$provenance$masque$reviewed_on_device)
  expect_false(result$mask$provenance$masque$reviewed_on_device)
  for (candidate in list(result$mask, result$snapshot)) {
    status <- sg_mask_status(candidate)
    expect_identical(status$status, "staged")
    expect_identical(status$parent_revision, sg_mask_revision(parent))
    expect_identical(candidate$image_id, fx$image$id)
    expect_identical(candidate$provenance$run, "baseline")
    expect_identical(candidate$plane, fx$image$plane)
    expect_identical(candidate$origin, fx$image$origin)
  }
  legend <- sg_mask_legend(result$mask)
  expect_identical(legend[1L, ], parent$legend[2L, ])
  expect_identical(legend$label[2L], 70001L)
  expect_identical(legend$object_id[2L], prior$object_id[3L])
  expect_true(nzchar(legend$object_id[2L], keepNA = TRUE))
  expect_false(legend$object_id[2L] %in% parent$legend$object_id)
  expect_true(all(is.na(legend[2L, c("class", "name", "score")])))
  expect_error(sg_review_mask(result$mask), class = "sg_conflict_error")
  expect_error(sg_replace_mask(parent, result$mask), class = "sg_conflict_error")
  expect_identical(sg_mask_status(parent)$status, "reviewed")
  expect_identical(parent$labels, fx$mask$labels)
})

test_that("standalone tablet documents create an image and a staged mask", {
  path <- masque_test_path()
  root <- withr::local_tempdir()
  pixels <- matrix(c(0, 0.2, 0.4, 0.6, 0.8, 1), 2L, 3L)
  preview <- png::writePNG(pixels)
  labels <- writeBin(c(0L, 257L, 257L, 90123L, 0L, 0L), raw(),
                     size = 4L, endian = "little")
  meta <- list(
    format = "etabli-masque-v1", name = "Standalone",
    width = 3L, height = 2L, reviewed = TRUE, next_id = 90124L,
    image_sha256 = digest::digest(preview, "sha256", serialize = FALSE),
    labels_sha256 = digest::digest(labels, "sha256", serialize = FALSE)
  )
  jsonlite::write_json(meta, file.path(root, "manifest.json"), auto_unbox = TRUE)
  writeBin(preview, file.path(root, "image.png"))
  writeBin(labels, file.path(root, "labels.bin"))
  zip::zipr(path, list.files(root), root = root)

  back <- sg_import_masque(path)
  expect_s3_class(back$image, "sg_image")
  expect_equal(back$image$pixels, pixels)
  expect_identical(back$mask$image_id, back$image$id)
  expect_identical(back$mask$labels, matrix(c(0L, 90123L, 257L, 0L, 257L, 0L), 2L))
  expect_true(back$reviewed_on_device)
  expect_identical(sg_mask_status(back$mask)$status, "staged")
  expect_error(sg_import_masque(path, back$image, back$mask), class = "sg_error")
})

test_that("linked returns require the original frame, legend and review state", {
  path <- masque_test_path()
  fx <- masque_fixture()
  sg_export_masque(fx$image, fx$mask, path)
  expect_error(sg_import_masque(path), class = "sg_error")
  expect_error(sg_import_masque(path, fx$image), class = "sg_error")
  expect_error(sg_import_masque(path, mask = fx$mask), class = "sg_error")
  altered <- fx$image
  altered$pixels[1L] <- altered$pixels[1L] + 1e-8
  expect_error(sg_import_masque(path, altered, fx$mask), class = "sg_error")
  altered <- fx$image
  altered$resolution$x_um <- 2
  expect_error(sg_import_masque(path, altered, fx$mask), class = "sg_error")
  stale <- fx$mask
  stale$legend$score[1L] <- 100L
  expect_error(sg_import_masque(path, fx$image, stale), class = "sg_error")
  stale <- fx$mask
  stale$labels[1L, 1L] <- 0L
  expect_error(sg_import_masque(path, fx$image, stale), class = "sg_error")
  reviewed <- sg_review_mask(fx$mask)
  err <- expect_error(sg_import_masque(path, fx$image, reviewed),
                      class = "sg_conflict_error")
  expect_identical(err$code, "REVISION_CONFLICT")
})

test_that("invalid exports leave new and existing destinations untouched", {
  path <- masque_test_path()
  fx <- masque_fixture()
  for (channels in list(0L, 2L, 1.5, 1:2, NA_integer_)) {
    expect_error(sg_export_masque(fx$image, fx$mask, path, channels = channels),
                 class = "sg_error")
  }
  expect_error(sg_export_masque(fx$image, fx$mask, path, name = "  "),
               class = "sg_error")
  wrong_id <- fx$mask
  wrong_id$image_id <- "other"
  reviewed <- sg_review_mask(fx$mask)
  reviewed$labels[1L, 1L] <- 0L
  for (invalid in list(
    wrong_id, reviewed,
    new_sg_mask(matrix(0L, 6L, 4L), plane = fx$image$plane,
                origin = fx$image$origin),
    new_sg_mask(fx$mask$labels, mask_type = "labelled",
                plane = fx$image$plane, origin = fx$image$origin)
  )) {
    expect_error(sg_export_masque(fx$image, invalid, path), class = "sg_error")
  }
  wrong <- fx$mask
  wrong$plane$t <- 3L
  expect_error(sg_export_masque(fx$image, wrong, path), class = "sg_error")
  wrong <- fx$mask
  wrong$origin$x <- 0
  expect_error(sg_export_masque(fx$image, wrong, path), class = "sg_error")
  invalid <- fx$image
  invalid$metadata$hsi_valid <- matrix(FALSE, 4L, 6L)
  expect_error(sg_export_masque(invalid, fx$mask, path), class = "sg_error")
  invalid <- fx$image
  invalid$pixels[1L] <- NA_real_
  expect_error(sg_export_masque(invalid, fx$mask, path), class = "sg_error")
  expect_false(file.exists(path))
  bytes <- charToRaw("existing")
  writeBin(bytes, path)
  err <- expect_error(sg_export_masque(fx$image, fx$mask, path),
                      class = "sg_conflict_error")
  expect_identical(err$code, "DESTINATION_EXISTS")
  expect_identical(readBin(path, "raw", n = 100L), bytes)
})

test_that("altered files and incomplete or contradictory inventories fail", {
  path <- masque_test_path()
  fx <- masque_fixture()
  sg_export_masque(fx$image, fx$mask, path)
  reject <- function(edit) {
    changed <- masque_repack(path, edit = edit)
    expect_error(sg_import_masque(changed, fx$image, fx$mask), class = "sg_error")
  }
  reject(function(m, root) {
    writeLines("extra", file.path(root, "extra.txt"))
    m
  })
  reject(function(m, root) {
    unlink(file.path(root, "image.png"))
    m
  })
  reject(function(m, root) {
    m$source$channels <- list(7L)
    m
  })
  reject(function(m, root) {
    m$format <- "etabli-masque-v2"
    m
  })
  reject(function(m, root) {
    m$labels_sha256 <- strrep("0", 64L)
    m
  })
  reject(function(m, root) {
    m$image_sha256 <- strrep("0", 64L)
    m
  })
  reject(function(m, root) {
    m$reviewed_sha256 <- m$labels_sha256
    m
  })
  reject(function(m, root) {
    bytes <- png::writePNG(matrix(0, 4L, 6L))
    writeBin(bytes, file.path(root, "image.png"))
    m$image_sha256 <- digest::digest(bytes, "sha256", serialize = FALSE)
    m
  })
  both <- masque_repack(path, snapshot = fx$mask$labels, edit = function(m, root) {
    m$reviewed <- TRUE
    m
  })
  expect_error(sg_import_masque(both, fx$image, fx$mask), class = "sg_error")
})

test_that("correct digests cannot legitimise broken or reused instance IDs", {
  path <- masque_test_path()
  fx <- masque_fixture()
  sg_export_masque(fx$image, fx$mask, path)
  for (id in c(-1L, 6L, 301L)) {
    labels <- fx$mask$labels
    labels[4L, 1L] <- id
    candidate <- masque_repack(path, labels)
    previous <- masque_repack(path, snapshot = labels)
    for (bad in c(candidate, previous)) {
      expect_error(sg_import_masque(bad, fx$image, fx$mask), class = "sg_error")
    }
  }
  reset <- masque_repack(path, edit = function(m, root) {
    m$next_id <- 70000L
    m
  })
  expect_error(sg_import_masque(reset, fx$image, fx$mask), class = "sg_error")
})

test_that("a Masque preview must be one opaque frame matching its declared size", {
  skip_if_not_installed("png")
  pixels <- array(seq_len(18) / 255, c(2L, 3L, 3L))
  rgba <- array(c(pixels, rep(1, 6L)), c(2L, 3L, 4L))
  bytes <- png::writePNG(rgba)
  expect_equal(.sg_masque_png(bytes, 3L, 2L), pixels)
  expect_error(.sg_masque_png(bytes, 2L, 3L), class = "sg_integrity_error")
  rgba[1L, 1L, 4L] <- 0
  expect_error(.sg_masque_png(png::writePNG(rgba), 3L, 2L), class = "sg_integrity_error")
  chunk <- c(charToRaw("acTL"), writeBin(c(2L, 0L), raw(), endian = "big"))
  control <- c(writeBin(8L, raw(), endian = "big"), chunk,
               digest::digest(chunk, "crc32", serialize = FALSE, raw = TRUE))
  animated <- c(bytes[1:33], control, bytes[-(1:33)])
  expect_error(.sg_masque_png(animated, 3L, 2L), "single opaque preview")
  expect_error(.sg_masque_png(bytes[1:32], 3L, 2L), class = "sg_integrity_error")
})

test_that("Masque display names agree with the tablet's Unicode byte limit", {
  path <- masque_test_path()
  fx <- masque_fixture()
  full <- strrep("\u00c4", 80L)
  for (name in c("\u00a0", "\u2009", "\u3000", paste0(full, "a"))) {
    expect_error(sg_export_masque(fx$image, fx$mask, path, name = name),
                 class = "sg_error")
    expect_false(file.exists(path))
  }
  sg_export_masque(fx$image, fx$mask, path, name = full)
  expect_identical(sg_import_masque(path, fx$image, fx$mask)$name, full)
  blank <- masque_repack(path, edit = function(m, root) {
    m$name <- "\u00a0\u2009\u3000"
    m
  })
  expect_error(sg_import_masque(blank, fx$image, fx$mask), class = "sg_error")
})
