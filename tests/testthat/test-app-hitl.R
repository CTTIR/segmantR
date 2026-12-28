app_hitl_field <- function(i = 1L, reviewed = TRUE) {
  image <- new_sg_image(array(seq_len(2048L) + i, c(32L, 32L, 2L)),
                        channels = c("Context", "Nuclei"), id = paste0("field-", i))
  labels <- matrix(0L, 32L, 32L)
  labels[4:8, 6:10] <- 7L
  mask <- new_sg_mask(labels, image_id = image$id)
  list(image = image, mask = if (reviewed) sg_review_mask(mask) else sg_stage_mask(mask))
}

test_that("pair collection needs explicit opt-in and a writable session", {
  page <- function(app) app$httpHandler(list(
    REQUEST_METHOD = "GET", PATH_INFO = "/", SCRIPT_NAME = "", QUERY_STRING = ""
  ))$content
  html <- page(sg_app(training_pairs = list()))
  for (marker in c('id="subject_id"', 'id="split"', "Add reviewed image",
                   "Finish and return pairs to R")) {
    expect_true(grepl(marker, html, fixed = TRUE), label = marker)
  }
  expect_error(sg_app(training_pairs = list(list(split = "train"))), class = "sg_error")
  local_mocked_bindings(.sg_app_return_pairs = function(pairs) fail("Unexpected finish"))
  field <- app_hitl_field()
  for (app in list(sg_app(field), sg_app(field, read_only = TRUE, training_pairs = list()))) {
    expect_false(grepl('id="add_pair"', page(app), fixed = TRUE))
    shiny::testServer(app, {
      session$setInputs(channel = "2", subject_id = "P01", split = "train",
                        add_pair = 1, clear_image = 1, finish_pairs = 1)
      expect_null(rv$training_pairs)
      expect_identical(rv$image, field$image)
      expect_identical(rv$reviewed, field$mask)
    })
  }
})

test_that("a reviewed pair uses the selected channel and an explicit subject and split", {
  handoff <- new.env()
  local_mocked_bindings(.sg_app_return_pairs = function(pairs) handoff$value <- pairs)
  field <- app_hitl_field(reviewed = FALSE)
  shiny::testServer(sg_app(field, training_pairs = list()), {
    session$setInputs(channel = "2", add_pair = 1)
    expect_length(rv$training_pairs, 0)
    session$setInputs(accept = 1, add_pair = 2)
    expect_match(rv$message, "pseudonymous")
    session$setInputs(subject_id = "P01", split = "val", add_pair = 3)
    expect_length(rv$training_pairs, 0)
    session$setInputs(split = "validation", add_pair = 4)
    expect_length(rv$training_pairs, 1)
    pair <- rv$training_pairs[[1L]]
    expect_identical(pair$image, field$image)
    expect_identical(pair$mask, rv$reviewed)
    expect_identical(pair$subject_id, "P01")
    expect_identical(pair$channel, 2L)
    expect_identical(pair$split, "validation")
    expect_match(output$pair_counts, "Train 0 | Validation 1 | Test 0", fixed = TRUE)
    session$setInputs(add_pair = 5)
    expect_length(rv$training_pairs, 1)
    session$setInputs(clear_image = 1)
    expect_null(rv$image)
    expect_null(rv$reviewed)
    expect_null(rv$subject_id)
    expect_null(rv$split)
    session$setInputs(finish_pairs = 1)
    expect_identical(handoff$value, list(pair))
  })
})

test_that("a pending Masque return blocks collection, image changes and finish", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  field <- app_hitl_field()
  prior <- app_hitl_field(2L)
  pairs <- sg_hitl_add(list(), prior$image, prior$mask, "P02", "train", channel = 2L)
  local_mocked_bindings(.sg_app_return_pairs = function(pairs) fail("Unexpected finish"))
  shiny::testServer(sg_app(field, training_pairs = pairs), {
    session$setInputs(channel = "2", subject_id = "P01", split = "test")
    path <- output$export_masque
    upload <- data.frame(name = "return.masque", datapath = path, size = file.size(path))
    session$setInputs(masque_file = upload, import_masque = 1)
    expect_identical(sg_mask_status(rv$candidate)$status, "staged")
    session$setInputs(add_pair = 1)
    expect_identical(rv$training_pairs, pairs)
    session$setInputs(clear_image = 1, finish_pairs = 1)
    expect_identical(rv$image, field$image)
    expect_identical(rv$reviewed, field$mask)
    session$setInputs(accept = 1)
    session$setInputs(subject_id = "P02", add_pair = 2)
    expect_match(rv$message, "SPLIT_LEAKAGE")
    expect_identical(rv$training_pairs, pairs)
    session$setInputs(subject_id = "P01", add_pair = 3)
    expect_length(rv$training_pairs, 2L)
    expect_match(output$pair_counts, "Train 1 | Validation 0 | Test 1", fixed = TRUE)
  })
})

test_that("changing an image requires a decision and revokes stale form values", {
  field <- app_hitl_field()
  local_mocked_bindings(.sg_app_return_pairs = function(pairs) fail("Unexpected finish"))
  suppressMessages(shiny::testServer(sg_app(field, training_pairs = list()), {
    session$setInputs(channel = "1", subject_id = "P01", split = "train",
                      example = "fluorescence_nuclei", load_example = 1)
    expect_identical(rv$image, field$image)
    expect_match(rv$message, "leave it out")
    session$setInputs(omit_review = TRUE, load_example = 2)
    expect_null(rv$reviewed)
    expect_null(rv$subject_id)
    expect_null(rv$split)
    expect_false(rv$omit)
    session$setInputs(protocol = "threshold.otsu.v1", param_min_area = 5L, run = 1)
    session$setInputs(accept = 1)
    expect_identical(sg_mask_status(rv$reviewed)$status, "reviewed")
    # testServer retains the old browser values until they are explicitly reset.
    session$setInputs(subject_id = "P02", add_pair = 1)
    expect_match(rv$message, "choose a split")
    expect_length(rv$training_pairs, 0)
    session$setInputs(clear_image = 1, finish_pairs = 1)
    expect_false(is.null(rv$reviewed))
  }))
})

test_that("ambiguous app options cannot silently open a writable session", {
  for (value in list(NA, logical(), c(TRUE, FALSE), 1L, "TRUE")) {
    expect_error(sg_app(read_only = value), class = "sg_validation_error")
  }
  expect_error(sg_app(read_only = FALSE, read_only = TRUE), class = "sg_validation_error")
  expect_error(sg_app(NULL, NULL, "off", TRUE), class = "sg_validation_error")
})

test_that("a protocol cannot replace a candidate or approve an unseen result", {
  field <- app_hitl_field(reviewed = FALSE)
  suppressMessages(shiny::testServer(sg_app(field), {
    session$setInputs(channel = "1", protocol = "threshold.otsu.v1", run = 1)
    expect_identical(rv$candidate, field$mask)
    expect_null(rv$run)
    session$setInputs(example = "he_breast", load_example = 1)
    expect_identical(rv$image, field$image)
    expect_identical(rv$candidate, field$mask)
    session$setInputs(discard = 1)
    session$setInputs(run = 2, accept = 1)
    expect_match(rv$message, "Inspect")
    expect_null(rv$reviewed)
    expect_s3_class(rv$candidate, "sg_mask")
    session$setInputs(accept = 2)
    reviewed <- rv$reviewed
    expect_s3_class(reviewed, "sg_mask")
    session$setInputs(load_example = 2)
    expect_identical(rv$reviewed, reviewed)
    expect_identical(rv$image, field$image)
    session$setInputs(omit_review = TRUE, load_example = 3)
    expect_null(rv$reviewed)
    expect_null(rv$run)
    expect_false(rv$omit)
  }))
})

test_that("a draft can leave and return alongside the protected review", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  field <- app_hitl_field()
  suppressMessages(shiny::testServer(sg_app(field), {
    session$setInputs(protocol = "threshold.otsu.v1", channel = "2", run = 1)
    draft <- rv$candidate
    expect_false(identical(draft$labels, field$mask$labels))
    expect_match(output$export_source, "reviewed mask")
    session$setInputs(export_candidate = TRUE)
    expect_match(output$export_source, "current candidate")
    expect_match(output$masque_source, "current candidate")
    dir <- withr::local_tempdir()
    utils::unzip(output$export, exdir = dir)
    expect_equal(sg_import_interchange(dir)$mask$labels, draft$labels)
    path <- output$export_masque
    back <- sg_import_masque(path, field$image, draft)
    expect_identical(back$mask$labels, draft$labels)
    expect_false(back$reviewed_on_device)
    session$setInputs(channel = "1", confirm_overwrite = TRUE)
    upload <- data.frame(name = "draft.masque", datapath = path, size = file.size(path))
    session$setInputs(masque_file = upload, replace_masque = 1)
    expect_null(rv$run)
    expect_identical(rv$reviewed, field$mask)
    expect_identical(rv$candidate$labels, draft$labels)
    expect_identical(rv$channel, 2L)
    expect_false(rv$use_candidate)
    expect_match(output$masque_source, "reviewed mask")
    session$setInputs(accept = 1)
    expect_match(rv$message, "REVIEWED_OVERWRITE_DENIED")
    expect_identical(rv$reviewed, field$mask)
    session$setInputs(replace_masque = 2)
    expect_match(rv$message, "Choose one")
  }))
})

test_that("a new pending upload cannot reuse the previous file", {
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  field <- app_hitl_field()
  shiny::testServer(sg_app(field), {
    session$setInputs(channel = "2")
    path <- output$export_masque
    upload <- data.frame(name = "draft.masque", datapath = path, size = file.size(path))
    session$setInputs(masque_file = upload)
    session$setInputs(masque_selecting = TRUE, import_masque = 1)
    expect_null(rv$candidate)
    expect_identical(rv$reviewed, field$mask)
    expect_match(rv$message, "Choose one")
  })
})

test_that("proposal and preview channels take precedence over defaults", {
  field <- app_hitl_field()
  field$mask$provenance$hitl <- list(channel = "Nuclei")
  field$mask$provenance$masque <- list(channels = 1L)
  shiny::testServer(sg_app(field), {
    session$flushReact()
    expect_identical(rv$channel, 2L)
    expect_match(output$channel_ui$html, 'value="2" selected')
  })
  field$mask$provenance$hitl <- NULL
  field$mask$provenance$masque <- list(channels = 2L)
  shiny::testServer(sg_app(field), {
    expect_identical(rv$channel, 2L)
    session$setInputs(channel = "1")
    expect_identical(rv$channel, 1L)
  })
})

test_that("a resumed collection replaces only an explicitly reviewed correction", {
  field <- app_hitl_field()
  pairs <- sg_hitl_add(list(), field$image, field$mask, "P01", "test", 2L)
  handoff <- new.env()
  local_mocked_bindings(.sg_app_return_pairs = function(pairs) handoff$result <- pairs)
  labels <- field$mask$labels
  labels[20:22, 21:23] <- 8L
  field$mask <- sg_stage_mask(new_sg_mask(labels, image_id = field$image$id))
  shiny::testServer(sg_app(field, training_pairs = pairs), {
    session$setInputs(replace_pair = 1)
    expect_identical(collected_pair(), pairs[[1L]])
    expect_identical(rv$training_pairs, pairs)
    expect_identical(rv$channel, 2L)
    session$setInputs(accept = 1)
    expect_true(unadded_review())
    session$setInputs(add_pair = 1, subject_id = "other", split = "train")
    expect_identical(rv$training_pairs, pairs)
    session$setInputs(channel = "1", replace_pair = 2, finish_pairs = 1)
    expect_null(handoff$result)
    expect_identical(rv$training_pairs, pairs)
    session$setInputs(channel = "2", replace_pair = 3)
    expect_true(rv$pairs_changed)
    expect_false(unadded_review())
    expect_length(rv$training_pairs, 1L)
    pair <- rv$training_pairs[[1L]]
    expect_identical(pair$previous_revisions, pairs[[1L]]$annotation_revision)
    expect_identical(pair$mask$labels, labels)
    expect_identical(pair$subject_id, "P01")
    expect_identical(pair$channel, 2L)
    expect_identical(pair$split, "test")
    session$setInputs(finish_pairs = 2)
    expect_identical(handoff$result, list(pair))
  })
})

test_that("reloading a field and discarding a candidate keep the correct channel", {
  image <- sg_example_image("multiplex_4ch")
  shiny::testServer(sg_app(image), {
    session$setInputs(channel = "3", example = "multiplex_4ch", load_example = 1)
    expect_identical(rv$channel, 3L)
    session$setInputs(example = "he_breast", load_example = 2)
    expect_identical(rv$channel, 1L)
  })
  field <- app_hitl_field()
  field$mask$provenance$hitl <- list(channel = "Nuclei")
  suppressMessages(shiny::testServer(sg_app(field), {
    session$setInputs(protocol = "threshold.otsu.v1", channel = "1", run = 1)
    expect_identical(rv$channel, 1L)
    session$setInputs(discard = 1)
    expect_identical(rv$channel, 2L)
    expect_identical(rv$reviewed, field$mask)
  }))
})

test_that("a different field or stale review cannot reach the review controls", {
  field <- app_hitl_field()
  wrong <- app_hitl_field(2L, reviewed = FALSE)
  expect_error(sg_app(list(image = field$image, mask = wrong$mask)), class = "sg_error")
  moved <- field
  moved$mask$origin$x <- 10
  expect_error(sg_app(moved), class = "sg_error")
  changed <- field
  changed$mask$labels[1, 1] <- 42L
  expect_error(sg_app(changed), class = "sg_conflict_error")
  edited <- field
  edited$mask$provenance$masque <- list(source_image = .sg_masque_image_key(field$image))
  edited$image$pixels[1, 1, 1] <- -1
  expect_error(sg_app(edited), class = "sg_conflict_error")
})

test_that("binding a canvas copy preserves an unbound Masque source", {
  skip_if_not_installed("magick")
  skip_if_not_installed("htmlwidgets")
  skip_if_not_installed("png")
  skip_if_not_installed("zip", "3.0.0")
  field <- app_hitl_field()
  field$mask$image_id <- NULL
  shiny::testServer(sg_app(field), {
    session$setInputs(channel = "2")
    expect_identical(canvas_state()$mask$image_id, field$image$id)
    expect_no_error(output$cell_canvas)
    expect_identical(rv$reviewed, field$mask)
    expect_no_error(sg_import_masque(output$export_masque, field$image, field$mask))
  })
})
