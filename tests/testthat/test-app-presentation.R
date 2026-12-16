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
