# Testable Shiny application builder

#' Build the segmantR Shiny application
#'
#' Returns a `shiny.appobj` built from package code, with explicit input
#' objects instead of global options. The app offers image/channel/band
#' selection, a protocol picker with a parameter form generated from the
#' protocol registry, mask overlay, backend status for optional DNN
#' protocols, a staged/reviewed workflow with explicit overwrite
#' confirmation, and export of a neutral interchange bundle.
#'
#' With the optional packages `png` and `zip` (3.0.0 or later), the Masque
#' panel exports the selected channel and the reviewed mask, falling back
#' to the current candidate or an empty mask. Return the file to the same
#' image and mask.
#' To import a standalone tablet document, start with an empty workspace.
#' Every import is staged for review, including masks reviewed on the tablet.
#' The app respects the existing Shiny upload limit.
#'
#' @param input `NULL`, an `sg_image`, an `sg_mask`, a list with `image`
#'   and/or `mask`, or the path of an interchange bundle (imported as staged).
#' @param state Optional list with initial `protocol` (id) and `parameters`
#'   (named list of overrides).
#' @param control `"off"`. The local control service
#'   (`segmantR-control-v1`) is planned and not implemented; other values
#'   signal an `sg_capability_error`.
#' @param ... Options: `read_only` (logical, prevents changes to the workspace
#'   but allows downloads).
#'
#' @return A `shiny.appobj`.
#' @seealso [sg_run_app()], [sg_export_masque()], [sg_import_masque()],
#'   [sg_control_capabilities()]
#' @export
#' @examples
#' app <- sg_app(list(image = sg_example_image("fluorescence_nuclei")))
#' class(app)
#' if (interactive()) {
#'   shiny::runApp(app)
#' }
sg_app <- function(input = NULL, state = NULL, control = "off", ...) {
  opts <- list(...)
  unknown <- setdiff(names(opts), "read_only")
  if (length(unknown)) {
    .sg_abort("Unknown app option{?s} {.val {unknown}}.",
              code = "UNKNOWN_PARAMETER")
  }
  if (!identical(control, "off")) {
    .sg_abort(
      c("The segmantR control service is planned but not implemented.",
        "i" = "Use {.code control = \"off\"}; see {.fn sg_control_capabilities}."),
      class = "sg_capability_error", code = "CAPABILITY_UNAVAILABLE"
    )
  }
  initial <- .sg_app_initial(input)
  protos <- sg_protocol_list()
  protos <- protos[protos$family != "postprocess" &
                     protos$id != "propagate.voronoi.v1", , drop = FALSE]
  default_protocol <- state$protocol %||% "threshold.otsu.v1"
  if (!default_protocol %in% protos$id) {
    .sg_abort("Initial protocol {.val {default_protocol}} is not available in the app.",
              code = "PROTOCOL_NOT_FOUND", class = "sg_protocol_error")
  }
  read_only <- isTRUE(opts$read_only)
  masque_available <- tryCatch({
    .sg_masque_require()
    TRUE
  }, sg_capability_error = function(e) FALSE)
  masque_help <- "Install png and zip (version 3.0.0 or later) for tablet exchange."
  upload_limit <- min(64 * 2^20, getOption("shiny.maxRequestSize", 5 * 2^20))
  choices <- stats::setNames(
    protos$id,
    paste0(protos$title, ifelse(protos$status == "optional",
                                " (optional backend)", ""))
  )
  ui <- shiny::fluidPage(
    title = "segmantR",
    shiny::tags$header(
      class = "cttir-hsi-bar",
      .cttir_brand_logo(height = 54, mode = "dark"),
      shiny::h1(class = "cttir-hsi-title", "segmantR"),
      shiny::span(class = "sg-purpose", "Cell segmentation and review"),
      if (read_only) shiny::strong(class = "sg-read-only", "Read only")
    ),
    shiny::tags$main(
      class = "sg-layout",
      shiny::tags$aside(
        class = "sg-settings", `aria-label` = "Segmentation settings",
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Image"),
          shiny::selectInput("example", "Example dataset",
            choices = c("Fluorescence nuclei" = "fluorescence_nuclei",
                        "H&E breast" = "he_breast",
                        "Four-channel multiplex" = "multiplex_4ch")),
          if (!read_only) shiny::actionButton("load_example", "Load example"),
          shiny::uiOutput("channel_ui")
        ),
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Protocol"),
          shiny::selectInput("protocol", "Segmentation protocol",
                             choices = choices, selected = default_protocol),
          shiny::textOutput("backend_status"),
          shiny::uiOutput("parameter_ui"),
          shiny::actionButton("run", "Run protocol", class = if (read_only)
            "btn-primary disabled" else "btn-primary")
        )
      ),
      shiny::div(
        class = "sg-inspection",
        shiny::div(
          role = "status", `aria-live` = "polite",
          shiny::verbatimTextOutput("message")
        ),
        shiny::conditionalPanel(
          "!output.has_image",
          shiny::div(
            class = "sg-panel sg-empty",
            shiny::h2("Choose an image"),
            shiny::p("Load an example to preview a channel and run a protocol."),
            shiny::p("You can also pass your own image to ", shiny::code("sg_app()"), ".")
          )
        ),
        shiny::conditionalPanel(
          "output.has_image",
          shiny::div(
            class = "sg-views",
            shiny::tags$section(
              class = "sg-panel",
              shiny::h2("Mask overlay"),
              shiny::plotOutput("overlay", height = "400px")
            ),
            shiny::tags$section(
              class = "sg-panel",
              shiny::h2("Cell boundaries"),
              shiny::uiOutput("cell_canvas_ui"),
              shiny::selectInput("cell_tool", "Cell annotation tool",
                c("Pan" = "pan", "Rectangle" = "rect", "Polygon" = "polygon",
                  "Freehand" = "freehand", "Circle" = "circle",
                  "Edit" = "edit", "Erase" = "erase"))
            )
          )
        ),
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Measurements"),
          shiny::p(class = "sg-hint", "First 10 rows of the latest protocol run."),
          shiny::div(
            class = "sg-table", role = "region", tabindex = "0",
            `aria-label` = "Cell measurements",
            shiny::tableOutput("measurements")
          )
        )
      ),
      shiny::tags$aside(
        class = "sg-review", `aria-label` = "Mask review and export",
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Review"),
          shiny::textOutput("review_status"),
          shiny::p(class = "sg-hint",
                   "Check the candidate against the image before accepting it."),
          shiny::checkboxInput("confirm_overwrite",
            "Replace the reviewed mask (explicit overwrite)", value = FALSE),
          shiny::actionButton("accept", "Mark candidate as reviewed",
                              class = if (read_only) "disabled" else "sg-accept"),
          if (!read_only) shiny::actionButton("discard", "Discard candidate")
        ),
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Export"),
          shiny::p(class = "sg-hint",
            "Export uses the reviewed mask when available. Otherwise it uses the candidate."),
          shiny::downloadButton("export", "Export interchange bundle (.zip)")
        ),
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Masque"),
          if (!masque_available) {
            shiny::helpText(masque_help)
          } else {
            shiny::tagList(
              shiny::conditionalPanel(
                "output.has_image",
                shiny::p(class = "sg-hint",
                  shiny::textOutput("masque_source", inline = TRUE)),
                shiny::downloadButton("export_masque", "Download .masque")
              ),
              if (!read_only) shiny::tagList(
                shiny::conditionalPanel("output.has_image",
                  shiny::p(class = "sg-hint",
                    "Keep this image and mask open until you load the return.")),
                shiny::conditionalPanel("!output.has_image",
                  shiny::p(class = "sg-hint",
                    "Open a file created on iPad. For a return from R,",
                    "load the original image and mask first.")),
                shiny::fileInput("masque_file", "File from Masque",
                                 accept = ".masque"),
                shiny::p(class = "sg-hint", sprintf(
                  "Upload limit of %g MiB. The server may apply a lower limit.",
                  upload_limit / 2^20)),
                shiny::conditionalPanel(
                  "!output.has_candidate",
                  shiny::actionButton("import_masque", "Stage for review")
                ),
                shiny::conditionalPanel(
                  "output.has_candidate",
                  shiny::p(class = "sg-hint",
                    "This replaces the current candidate. The reviewed mask is kept."),
                  shiny::actionButton("replace_masque", "Replace candidate with return")
                )
              )
            )
          }
        )
      )
    )
  )
  server <- function(input, output, session) {
    rv <- shiny::reactiveValues(
      image = initial$image,
      candidate = initial$candidate,
      reviewed = initial$reviewed,
      run = NULL,
      message = initial$message %||% "Ready."
    )
    set_message <- function(txt) rv$message <- txt
    run_guarded <- function(expr) {
      tryCatch(expr, sg_error = function(e) {
        set_message(paste0("[", e$code %||% "ERROR", "] ",
                           cli::ansi_strip(conditionMessage(e))))
        NULL
      })
    }

    # A browser update is asynchronous. Revoke consent on the server as
    # soon as either mask changes, even before the checkbox is redrawn.
    overwrite_allowed <- shiny::reactiveVal(FALSE)
    reset_overwrite <- function() {
      overwrite_allowed(FALSE)
      shiny::updateCheckboxInput(session, "confirm_overwrite", value = FALSE)
    }
    shiny::observeEvent(input$confirm_overwrite, {
      overwrite_allowed(isTRUE(input$confirm_overwrite) &&
                          !is.null(rv$candidate) && !is.null(rv$reviewed))
    }, priority = 100)

    shiny::observeEvent(input$load_example, {
      if (read_only) return(set_message("The app is read-only."))
      rv$image <- sg_example_image(input$example)
      reset_overwrite()
      rv$candidate <- NULL
      rv$reviewed <- NULL
      rv$run <- NULL
      set_message(paste("Loaded example", input$example))
    })

    output$has_image <- shiny::reactive(!is.null(rv$image))
    shiny::outputOptions(output, "has_image", suspendWhenHidden = FALSE)
    output$has_candidate <- shiny::reactive(!is.null(rv$candidate))
    shiny::outputOptions(output, "has_candidate", suspendWhenHidden = FALSE)

    output$channel_ui <- shiny::renderUI({
      img <- rv$image
      if (is.null(img)) return(shiny::helpText("No image loaded."))
      ch <- img$channels
      bands <- img$bands
      items <- list(shiny::selectInput(
        "channel", "Channel / band",
        choices = stats::setNames(seq_along(ch), ch), selected = 1L
      ))
      if (!is.null(bands) && any(!is.na(bands$wavelength_nm))) {
        items <- c(items, list(
          shiny::selectInput("band_operation", "Band operation",
                             choices = .sg_band_operations),
          shiny::numericInput("band_a_nm", "Band a (nm)", NA),
          shiny::numericInput("band_b_nm", "Band b (nm)", NA)
        ))
      }
      do.call(shiny::tagList, items)
    })

    output$parameter_ui <- shiny::renderUI({
      shiny::req(input$protocol)
      spec <- sg_protocol_schema(input$protocol)
      spec <- spec[!spec$name %in% .sg_selection_params, , drop = FALSE]
      overrides <- if (identical(input$protocol, default_protocol))
        state$parameters %||% list() else list()
      widgets <- lapply(seq_len(nrow(spec)), function(i) {
        .sg_param_widget(spec[i, ], overrides[[spec$name[i]]])
      })
      do.call(shiny::tagList, widgets)
    })

    output$backend_status <- shiny::renderText({
      shiny::req(input$protocol)
      p <- sg_protocol_get(input$protocol)
      if (!isTRUE(p$runtime_profile$requires_python)) {
        return("Backend: segmantR core (no Python required).")
      }
      paste0("Backend: ", p$method$backend,
             " - checked when the protocol runs. ",
             p$runtime_profile$install_hint %||% "")
    })

    collect_params <- function() {
      spec <- sg_protocol_schema(input$protocol)
      spec <- spec[!spec$name %in% .sg_selection_params, , drop = FALSE]
      out <- list()
      for (i in seq_len(nrow(spec))) {
        nm <- spec$name[i]
        val <- input[[paste0("param_", nm)]]
        if (is.null(val)) next
        if (spec$type[i] %in% c("integer", "number")) {
          if (is.na(val)) {
            if (spec$nullable[i]) out[nm] <- list(NULL)
            next
          }
          val <- if (spec$type[i] == "integer") as.integer(val) else
            as.numeric(val)
          if (length(spec$enum[[i]])) val <- as.integer(val)
        } else if (spec$type[i] == "string") {
          if (!nzchar(val)) {
            if (spec$nullable[i]) out[nm] <- list(NULL)
            next
          }
        }
        out[nm] <- list(val)
      }
      p <- sg_protocol_get(input$protocol)
      pnames <- names(p$parameters)
      if (!is.null(input$channel) && "channel" %in% pnames) {
        out$channel <- as.integer(input$channel)
      }
      if (!is.null(input$band_operation) &&
          !identical(input$band_operation, "none") &&
          "band_operation" %in% pnames) {
        out$channel <- NULL
        out$band_operation <- input$band_operation
        out$band_a_nm <- input$band_a_nm
        out$band_b_nm <- input$band_b_nm
      }
      out
    }

    shiny::observeEvent(input$run, {
      if (read_only) {
        set_message("The app is read-only.")
        return()
      }
      if (is.null(rv$image)) {
        set_message("Load an image first.")
        return()
      }
      params <- collect_params()
      run <- run_guarded(do.call(sg_protocol_run, c(
        list(image = rv$image, protocol = input$protocol), params,
        list(output = "run")
      )))
      if (is.null(run)) return()
      rv$run <- run
      if (!identical(run$record$status, "succeeded")) {
        set_message(paste0("Run ", run$record$status, ": ",
                           run$record$error$message %||% ""))
        return()
      }
      cand <- run$mask
      if (.sg_review(cand)$status == "draft") {
        cand <- sg_stage_mask(cand, source = paste(input$protocol, "app run"))
      }
      rv$candidate <- cand
      reset_overwrite()
      set_message(sprintf("%s: %d object(s) staged for review (revision %s).",
                          input$protocol, run$record$outputs$mask$label_count,
                          substr(run$record$outputs$mask$revision, 1, 19)))
    })

    shiny::observeEvent(input$accept, {
      if (read_only) {
        set_message("The app is read-only.")
        return()
      }
      cand <- rv$candidate
      if (is.null(cand)) {
        set_message("There is no staged candidate.")
        return()
      }
      res <- run_guarded({
        base <- if (is.null(rv$reviewed)) {
          cand
        } else {
          sg_replace_mask(rv$reviewed, cand,
                          expected_revision = sg_mask_revision(rv$reviewed),
                          overwrite = overwrite_allowed())
        }
        sg_review_mask(base, reviewer = "app",
                       expected_revision = sg_mask_revision(base))
      })
      if (is.null(res)) return()
      rv$reviewed <- res
      rv$candidate <- NULL
      reset_overwrite()
      set_message(paste("Reviewed revision", sg_mask_revision(res)))
    })

    shiny::observeEvent(input$discard, {
      if (read_only) return(set_message("The app is read-only."))
      rv$candidate <- NULL
      rv$run <- NULL
      reset_overwrite()
      set_message("Candidate discarded; reviewed data unchanged.")
    })

    output$review_status <- shiny::renderText({
      rev <- if (is.null(rv$reviewed)) "none" else
        substr(sg_mask_revision(rv$reviewed), 1, 19)
      cand <- if (is.null(rv$candidate)) "none" else
        paste(.sg_review(rv$candidate)$status,
              substr(sg_mask_revision(rv$candidate), 1, 19))
      paste0("Reviewed: ", rev, " | Candidate: ", cand)
    })

    output$overlay <- shiny::renderPlot({
      shiny::req(rv$image)
      mask <- rv$candidate %||% rv$reviewed
      ch <- as.integer(input$channel %||% 1L)
      print(sg_plot_overlay(rv$image, mask, channel = ch))
    })

    output$cell_canvas_ui <- shiny::renderUI({
      if (!requireNamespace("htmlwidgets", quietly = TRUE) ||
          !requireNamespace("magick", quietly = TRUE)) {
        return(shiny::helpText("Install htmlwidgets and magick to draw cell boundaries."))
      }
      sgCanvasOutput("cell_canvas", height = "400px")
    })
    if (requireNamespace("htmlwidgets", quietly = TRUE) &&
        requireNamespace("magick", quietly = TRUE)) {
      canvas_state <- shiny::reactive({
        shiny::req(rv$image)
        mask <- rv$candidate %||% rv$reviewed
        if (is.null(mask)) mask <- new_sg_mask(
          matrix(0L, dim(rv$image$pixels)[1], dim(rv$image$pixels)[2]),
          image_id = rv$image$id, origin = rv$image$origin, plane = rv$image$plane)
        list(image = rv$image, mask = mask, revision = sg_mask_revision(mask))
      })
      output$cell_canvas <- renderSgCanvas({
        x <- canvas_state()
        sg_canvas(x$image, x$mask, channel = as.integer(input$channel %||% 1L),
                  tool = if (read_only) "pan" else input$cell_tool %||% "pan")
      })
      correct_canvas <- function(action, event) {
        if (read_only) return()
        x <- canvas_state()
        payload <- event$payload
        id <- if (action == "erase") payload else payload$roi_id
        result <- run_guarded(sg_canvas_correct(x$mask,
          geometry = if (action != "erase") payload$geometry else NULL, action,
          cell_id = if (!is.null(id)) as.integer(id) else NULL,
          expected_revision = event$revision))
        if (!is.null(result)) {
          rv$candidate <- result
          rv$run <- NULL
          reset_overwrite()
          set_message("Cell correction staged. Review before exporting.")
        }
      }
      shiny::observeEvent(input$cell_canvas_created, {
        correct_canvas("add", input$cell_canvas_created)
      })
      shiny::observeEvent(input$cell_canvas_edited, {
        correct_canvas("edit", input$cell_canvas_edited)
      })
      shiny::observeEvent(input$cell_canvas_erased, {
        correct_canvas("erase", input$cell_canvas_erased)
      })
    }

    output$message <- shiny::renderText(rv$message)

    output$measurements <- shiny::renderTable({
      shiny::req(rv$run, rv$run$measurements)
      utils::head(as.data.frame(rv$run$measurements), 10L)
    })

    import_masque <- function(replace) {
      if (read_only) return(set_message("The app is read-only."))
      if (!masque_available) return(set_message(masque_help))
      upload <- input$masque_file
      if (!is.data.frame(upload) || nrow(upload) != 1L ||
          !is.character(upload$name) || !is.character(upload$datapath) ||
          !identical(tolower(tools::file_ext(upload$name)), "masque")) {
        return(set_message("Choose one .masque file first."))
      }
      size <- file.size(upload$datapath)
      if (!is.finite(size) || size <= 0 || size > upload_limit) {
        return(set_message("The Masque file is missing, empty or exceeds the upload limit."))
      }
      if (replace && is.null(rv$candidate)) {
        return(set_message("There is no candidate to replace."))
      }
      if (!replace && !is.null(rv$candidate)) {
        return(set_message(
          "Choose 'Replace candidate with return' to replace the current candidate."
        ))
      }
      mask <- rv$reviewed %||% rv$candidate
      if (is.null(rv$image) && !is.null(mask)) {
        return(set_message("Load the original image and mask together before importing."))
      }
      # Do not echo server paths, client filenames or parser errors in the browser.
      result <- tryCatch(
        sg_import_masque(upload$datapath, image = rv$image, mask = mask),
        error = function(e) NULL
      )
      if (is.null(result)) {
        return(set_message(paste(
          "Cannot import Masque. Check the file and the original image and mask.",
          "Standalone files require an empty session."
        )))
      }
      if (is.null(rv$image)) rv$image <- result$image
      rv$candidate <- result$mask
      rv$run <- NULL
      reset_overwrite()
      set_message(if (isTRUE(result$reviewed_on_device)) {
        "Marked as reviewed in Masque. Candidate staged for separate review in R."
      } else if (!is.null(result$snapshot)) {
        paste("Masque draft staged for review in R.",
              "The tablet's earlier review is available through sg_import_masque().")
      } else {
        "Masque draft staged for review in R."
      })
    }
    shiny::observeEvent(input$import_masque, import_masque(FALSE))
    shiny::observeEvent(input$replace_masque, import_masque(TRUE))

    output$masque_source <- shiny::renderText({
      layer <- if (!is.null(rv$reviewed)) {
        "the reviewed mask"
      } else if (!is.null(rv$candidate)) {
        "the current candidate"
      } else {
        "a blank mask"
      }
      paste0("Export the selected channel with ", layer, ".")
    })

    output$export_masque <- shiny::downloadHandler(
      filename = "segmantR.masque",
      contentType = "application/vnd.etabli.masque+zip",
      content = function(file) {
        if (!masque_available) stop(masque_help)
        if (is.null(rv$image)) stop("Load an image first.")
        # The API requires a new file. Shiny may supply an existing destination.
        path <- tempfile(fileext = ".masque")
        on.exit(unlink(path), add = TRUE)
        ok <- tryCatch({
          sg_export_masque(rv$image, rv$reviewed %||% rv$candidate, path,
                           channels = as.integer(input$channel %||% 1L))
          file.copy(path, file, overwrite = TRUE)
        }, warning = function(e) FALSE, error = function(e) FALSE)
        if (!isTRUE(ok)) {
          msg <- "Cannot export Masque. Check the selected channel and instance mask."
          set_message(msg)
          stop(msg, call. = FALSE)
        }
      }
    )

    output$export <- shiny::downloadHandler(
      filename = function() "segmantR-bundle.zip",
      content = function(file) {
        mask <- rv$reviewed %||% rv$candidate
        if (is.null(mask)) {
          stop("Nothing to export.")
        }
        dir <- tempfile("sg_app_export_")
        on.exit(unlink(dir, recursive = TRUE), add = TRUE)
        sg_export_interchange(list(image = rv$image, mask = mask,
                                   run = if (is.null(rv$reviewed)) rv$run),
                              dir, image = NULL)
        .sg_zip_dir(dir, file)
      }
    )
  }
  shiny::shinyApp(ui, server)
}

#' Normalise app input
#' @noRd
.sg_app_initial <- function(input) {
  out <- list(image = NULL, candidate = NULL, reviewed = NULL, message = NULL)
  if (is.null(input)) return(out)
  if (is.character(input) && length(input) == 1L) {
    rep <- sg_import_interchange(input)
    out$image <- rep$image
    out$candidate <- rep$mask
    out$message <- "Imported bundle; the mask is staged for review."
    return(out)
  }
  if (inherits(input, "sg_image")) {
    out$image <- input
    return(out)
  }
  if (inherits(input, "sg_mask")) input <- list(mask = input)
  if (is.list(input)) {
    if (!is.null(input$image)) .sg_assert_image(input$image)
    out$image <- input$image
    if (!is.null(input$mask)) {
      .sg_assert_mask(input$mask)
      if (.sg_review(input$mask)$status == "reviewed") {
        out$reviewed <- input$mask
      } else {
        out$candidate <- input$mask
      }
    }
    return(out)
  }
  .sg_abort("Unsupported app input.", code = "VALIDATION_FAILED")
}

#' Shiny input widget for one protocol parameter
#' @noRd
.sg_param_widget <- function(row, override = NULL) {
  id <- paste0("param_", row$name)
  label <- paste0(row$name, if (!is.na(row$unit) && row$unit != "none")
    paste0(" [", row$unit, "]") else "")
  default <- override %||% row$default[[1]]
  enum <- row$enum[[1]]
  if (length(enum)) {
    return(shiny::selectInput(id, label, choices = as.character(enum),
                              selected = as.character(default)))
  }
  switch(
    row$type,
    boolean = shiny::checkboxInput(id, label, value = isTRUE(default)),
    string = shiny::textInput(id, label, value = default %||% ""),
    shiny::numericInput(
      id, label, value = if (is.null(default)) NA else default,
      min = if (is.na(row$minimum)) NA else row$minimum,
      max = if (is.na(row$maximum)) NA else row$maximum,
      step = if (row$type == "integer") 1 else NA
    )
  )
}

#' Control service capabilities (segmantR-control-v1)
#'
#' The local control service lets a partner (qupflowR, hyperannotatR) drive a
#' running segmantR app through typed commands. It is **planned** and not
#' implemented; this function reports the planned contract so partners can
#' check for it without guessing. It never starts a server.
#'
#' @return A list with `schema`, `status` (`"planned"`), `implemented`
#'   (`FALSE`), `default` (`"off"`), `planned_commands` and
#'   `security_requirements`.
#' @export
#' @examples
#' sg_control_capabilities()$status
sg_control_capabilities <- function() {
  list(
    schema = "segmantR-control-v1",
    schema_version = "0.0.0",
    status = "planned",
    implemented = FALSE,
    default = "off",
    reason = paste("Contract drafted in INTEROP.md; no server, contract or",
                   "browser tests exist yet, so it is not offered."),
    planned_functions = c("sg_control_start", "sg_control_stop",
                          "sg_control_capabilities", "sg_control_state",
                          "sg_control_events", "sg_control_command"),
    planned_commands = c("session.load", "view.set_plane", "protocol.validate",
                         "protocol.run", "mask.preview", "mask.stage",
                         "mask.review", "bundle.export", "service.close"),
    security_requirements = c(
      "loopback only (127.0.0.1)", "random short-lived bearer token with TTL",
      "request size and path limits", "request_id on every request",
      "expected_revision on every mutation", "idempotency keys",
      "no eval, DOM or free code endpoints",
      "stops only its own service"
    )
  )
}
