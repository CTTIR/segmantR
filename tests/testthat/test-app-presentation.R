test_that("the app contains a named workspace and a local table scroller", {
  response <- sg_app()$httpHandler(list(
    REQUEST_METHOD = "GET", PATH_INFO = "/", SCRIPT_NAME = "", QUERY_STRING = ""
  ))
  expect_equal(response$status, 200)
  page <- response$content
  for (marker in c('data-cttir-mode="dark"', "cttir-hsi-bar", "sg-layout",
                   'aria-label="Cell measurements"', 'role="status"',
                   'id="run"', 'id="export"', 'id="cell_tool"',
                   'id="review_status"', 'id="measurements"')) {
    expect_true(grepl(marker, page, fixed = TRUE), label = marker)
  }
  expect_true(grepl("--hsi-navy:", page, fixed = TRUE))
  expect_true(grepl("overflow-x: auto", page, fixed = TRUE))
})

test_that("appearance settings stay available in review and read-only views", {
  for (app in list(sg_app(training_pairs = list()), sg_app(read_only = TRUE))) {
    page <- app$httpHandler(list(
      REQUEST_METHOD = "GET", PATH_INFO = "/", SCRIPT_NAME = "", QUERY_STRING = ""
    ))$content
    for (marker in c('class="sg-appearance"', "Accent colour", 'type="color"',
                     'value="system"', 'value="light"', 'value="dark"',
                     "prefers-color-scheme", "prefers-contrast", 'aria-atomic="true"')) {
      expect_true(grepl(marker, page, fixed = TRUE), label = marker)
    }
  }
})

test_that("read-only screens omit editing controls and retain downloads", {
  page <- sg_app(read_only = TRUE)$httpHandler(list(
    REQUEST_METHOD = "GET", PATH_INFO = "/", SCRIPT_NAME = "", QUERY_STRING = ""
  ))$content
  for (id in c("run", "cell_tool", "confirm_overwrite", "accept", "discard", "load_example")) {
    expect_false(grepl(paste0('id="', id, '"'), page, fixed = TRUE), label = id)
  }
  expect_true(grepl('id="export"', page, fixed = TRUE))
})
