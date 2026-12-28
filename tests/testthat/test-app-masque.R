app_masque_upload <- function(path, name = "return.masque") {
  data.frame(name = name, size = file.size(path), type = "application/zip",
             datapath = path, stringsAsFactors = FALSE)
}

# Simulate a tablet adding an object at the top left of our synthetic image.
# A standalone tablet file has no R source record.
app_masque_return <- function(path, standalone = FALSE) {
  folder <- withr::local_tempdir()
  target <- withr::local_tempfile(fileext = ".masque", .local_envir = parent.frame())
  utils::unzip(path, exdir = folder)
  json <- file.path(folder, "manifest.json")
  meta <- jsonlite::read_json(json)
  labels <- file.path(folder, "labels.bin")
  values <- readBin(labels, "integer", n = meta$width * meta$height,
                    size = 4L, endian = "little")
  values[1] <- meta$next_id
  data <- writeBin(values, raw(), size = 4L, endian = "little")
  writeBin(data, labels)
  meta$labels_sha256 <- digest::digest(data, "sha256", serialize = FALSE)
  meta$next_id <- meta$next_id + 1L
  meta$reviewed <- TRUE
  if (standalone) meta$source <- NULL
  jsonlite::write_json(meta, json, auto_unbox = TRUE, digits = NA)
  zip::zipr(target, list.files(folder), root = folder)
  app_masque_upload(target)
}

test_that("the Masque panel respects optional packages and the configured upload limit", {
  withr::local_options(shiny.maxRequestSize = 2 * 2^20)
  page <- function(app) app$httpHandler(list(
    REQUEST_METHOD = "GET", PATH_INFO = "/", SCRIPT_NAME = "", QUERY_STRING = ""
  ))$content
  html <- page(sg_app())
  expect_equal(getOption("shiny.maxRequestSize"), 2 * 2^20)
  if (requireNamespace("png", quietly = TRUE) && requireNamespace("zip", quietly = TRUE) &&
      utils::packageVersion("zip") >= "3.0.0") {
    for (marker in c('id="export_masque"', 'id="masque_file"', 'accept=".masque"',
                     'id="import_masque"', 'id="replace_masque"', "2 MiB")) {
      expect_true(grepl(marker, html, fixed = TRUE), label = marker)
    }
    readonly <- page(sg_app(read_only = TRUE))
    expect_false(grepl('id="masque_file"', readonly, fixed = TRUE))
  } else {
    expect_match(html, "Install png and zip")
    expect_false(grepl('id="masque_file"', html, fixed = TRUE))
  }
})

test_that("missing Masque dependencies disable the exchange without disabling Shiny", {
  local_mocked_bindings(.sg_masque_require = function() {
    .sg_abort_unavailable("Masque", "Missing optional packages.")
  })
  app <- sg_app()
  shiny::testServer(app, {
    session$setInputs(import_masque = 1)
    expect_match(rv$message, "Install png and zip")
    expect_error(output$export_masque, "Install png and zip")
    expect_null(rv$image)
    expect_null(rv$candidate)
  })
})

test_that("Shiny exports the selected channel, then stages an image-only return", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  img <- sg_example_image("multiplex_4ch")
  shiny::testServer(sg_app(img), {
    session$setInputs(channel = "3")
    expect_match(output$masque_source, "blank mask")
    path <- output$export_masque
    expect_identical(basename(path), "segmantR.masque")
    folder <- withr::local_tempdir()
    utils::unzip(path, exdir = folder)
    meta <- jsonlite::read_json(file.path(folder, "manifest.json"))
    expect_identical(unlist(meta$source$channels), 3L)
    expect_equal(sum(sg_import_masque(path, img)$mask$labels), 0)
    upload <- app_masque_return(path)
    session$setInputs(masque_file = upload)
    expect_null(rv$candidate)
    session$setInputs(replace_masque = 1)
    expect_null(rv$candidate)
    session$setInputs(import_masque = 1)
    expect_match(rv$message, "separate review")
    expect_identical(rv$image, img)
    expect_identical(sg_mask_status(rv$candidate)$status, "staged")
    expect_equal(rv$candidate$labels[1, 1], 1)
    expect_null(rv$reviewed)

    # Without a reviewed mask the next export is bound to the candidate.
    expect_match(output$masque_source, "current candidate")
    next_file <- output$export_masque
    back <- sg_import_masque(next_file, img, rv$candidate)
    expect_identical(back$mask$labels, rv$candidate$labels)
    expect_false(back$reviewed_on_device)
  })
})

test_that("a return needs separate candidate and reviewed-mask decisions", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  img <- sg_example_image("fluorescence_nuclei")
  labels <- matrix(0L, nrow(img$pixels), ncol(img$pixels))
  labels[4:5, 6:8] <- 40L
  original <- sg_review_mask(new_sg_mask(labels), reviewer = "Reviewer")
  app <- sg_app(list(image = img, mask = original))
  suppressMessages(shiny::testServer(app, {
    session$setInputs(protocol = "threshold.otsu.v1", channel = "1",
                      param_min_area = 5, run = 1)
    previous <- rv$candidate
    run <- rv$run
    expect_s3_class(previous, "sg_mask")
    expect_false(is.null(run$measurements))
    expect_match(output$masque_source, "reviewed mask")
    path <- output$export_masque
    back <- sg_import_masque(path, img, original)
    expect_true(back$reviewed_on_device)
    expect_identical(back$mask$labels, original$labels)

    session$setInputs(confirm_overwrite = TRUE)
    upload <- app_masque_return(path)
    session$setInputs(masque_file = upload, import_masque = 1)
    expect_match(rv$message, "Replace candidate")
    expect_identical(rv$candidate, previous)
    expect_identical(rv$run, run)
    session$setInputs(replace_masque = 1)
    expect_null(rv$run)
    expect_identical(rv$reviewed, original)
    expect_equal(rv$candidate$labels[1, 1], 41)
    expect_identical(sg_mask_status(rv$candidate)$status, "staged")

    # testServer does not echo the browser's checkbox update. A previous
    # TRUE must be ineffective even when the browser has not yet responded.
    session$setInputs(accept = 1)
    expect_match(rv$message, "REVIEWED_OVERWRITE_DENIED")
    expect_identical(rv$reviewed, original)
    session$setInputs(confirm_overwrite = FALSE)
    session$setInputs(confirm_overwrite = TRUE, accept = 2)
    expect_null(rv$candidate)
    expect_equal(rv$reviewed$labels[1, 1], 41)
    expect_identical(sg_mask_status(rv$reviewed)$parent_revision,
                     sg_mask_revision(original))
  }))
})

test_that("standalone tablet documents require an empty workspace", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  img <- sg_example_image("fluorescence_nuclei")
  path <- withr::local_tempfile(fileext = ".masque")
  sg_export_masque(img, path = path)
  upload <- app_masque_return(path, standalone = TRUE)
  shiny::testServer(sg_app(), {
    session$setInputs(masque_file = app_masque_upload(path), import_masque = 1)
    expect_null(rv$image)
    expect_null(rv$candidate)
    session$setInputs(masque_file = upload, import_masque = 2)
    expect_s3_class(rv$image, "sg_image")
    expect_identical(rv$candidate$image_id, rv$image$id)
    expect_identical(sg_mask_status(rv$candidate)$status, "staged")
    expect_null(rv$reviewed)
  })
  shiny::testServer(sg_app(img), {
    session$setInputs(masque_file = upload, import_masque = 1)
    expect_match(rv$message, "empty session")
    expect_identical(rv$image, img)
    expect_null(rv$candidate)
  })
  mask <- sg_example_mask("fluorescence_nuclei")
  shiny::testServer(sg_app(mask), {
    session$setInputs(masque_file = upload, replace_masque = 1)
    expect_match(rv$message, "original image")
    expect_null(rv$image)
    expect_identical(rv$candidate, mask)
  })
})

test_that("the server rejects read-only mutations and malformed uploads", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  img <- sg_example_image("fluorescence_nuclei")
  withr::local_options(shiny.maxRequestSize = 512)
  shiny::testServer(sg_app(img), {
    session$setInputs(import_masque = 1)
    expect_match(rv$message, "Choose one")
    path <- withr::local_tempfile(fileext = ".masque")
    writeBin(raw(513L), path)
    session$setInputs(masque_file = app_masque_upload(path), import_masque = 2)
    expect_match(rv$message, "upload limit")
    writeBin(raw(10L), path)
    session$setInputs(masque_file = app_masque_upload(path), import_masque = 3)
    expect_match(rv$message, "Cannot import")
    expect_false(grepl(path, rv$message, fixed = TRUE))
    expect_identical(rv$image, img)
    expect_null(rv$candidate)
  })
  mask <- new_sg_mask(matrix(0L, nrow(img$pixels), ncol(img$pixels)))
  app <- sg_app(list(image = img, mask = mask), read_only = TRUE)
  shiny::testServer(app, {
    session$setInputs(channel = "1")
    path <- output$export_masque
    expect_true(file.exists(path))
    session$setInputs(masque_file = app_masque_upload(path), replace_masque = 1)
    expect_match(rv$message, "read-only")
    session$setInputs(import_masque = 1)
    expect_match(rv$message, "read-only")
    session$setInputs(discard = 1, example = "he_breast", load_example = 1)
    expect_identical(rv$candidate, mask)
    expect_identical(rv$image, img)
    expect_null(rv$reviewed)
  })
})
