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
#' to the current candidate or an empty mask. When both masks exist, you
#' can explicitly select the candidate for either export. Keep the same
#' image and source mask open for a return. A staged candidate must be
#' reviewed or discarded before a new protocol run or image change.
#' To import a standalone tablet document, start with an empty workspace.
#' Every import is staged for review, including masks reviewed on the tablet.
#' The app respects the existing Shiny upload limit.
#'
#' To collect reviewed training pairs, use a dedicated single-user session
#' with `pairs <- shiny::runApp(sg_app(training_pairs = list()))`. Select the
#' image channel, review the mask and assign a pseudonymous subject ID and
#' split before adding each image. For a corrected review of a collected
#' image, **Replace collected review** uses [sg_hitl_replace()] to keep the
#' original subject, split and channel. Clear the image to open another
#' tablet file. Only one browser session can collect at a time.
#' **Finish and return pairs to R** stops the whole app and returns
#' the collection to the caller. Save the pairs in R before training with
#' [sg_hitl_train()]. Closing the browser does not save the collection.
#'
#' @param input `NULL`, an `sg_image`, an `sg_mask`, a list with `image`
#'   and/or `mask`, or the path of an interchange bundle (imported as staged).
#' @param state Optional list with initial `protocol` (id) and `parameters`
#'   (named list of overrides).
#' @param control `"off"`. The local control service
#'   (`segmantR-control-v1`) is planned and not implemented; other values
#'   signal an `sg_capability_error`.
#' @param ... Options: `read_only` (logical, prevents changes to the workspace
#'   but allows downloads) and `training_pairs` (`NULL` by default, `list()`
#'   to start collecting or a list from [sg_hitl_add()] to resume).
#'   Collection controls are unavailable in read-only mode.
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
  if (length(opts) && (is.null(names(opts)) || any(!nzchar(names(opts))) ||
                       anyDuplicated(names(opts)))) {
    .sg_abort("Name each app option exactly once.", code = "UNKNOWN_PARAMETER")
  }
  unknown <- setdiff(names(opts), c("read_only", "training_pairs"))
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
  mask <- initial$candidate %||% initial$reviewed
  if (!is.null(mask) && !is.null(initial$image)) {
    .sg_canvas_binding(initial$image, .sg_app_display_mask(initial$image, mask))
  }
  if (!is.null(initial$reviewed) && !isTRUE(sg_mask_status(initial$reviewed)$consistent)) {
    .sg_abort("The mask was modified after review.", class = "sg_conflict_error",
              code = "REVISION_CONFLICT")
  }
  protos <- sg_protocol_list()
  protos <- protos[protos$family != "postprocess" &
                     protos$id != "propagate.voronoi.v1", , drop = FALSE]
  default_protocol <- state$protocol %||% "threshold.otsu.v1"
  if (!default_protocol %in% protos$id) {
    .sg_abort("Initial protocol {.val {default_protocol}} is not available in the app.",
              code = "PROTOCOL_NOT_FOUND", class = "sg_protocol_error")
  }
  read_only <- opts$read_only %||% FALSE
  if (!is.logical(read_only) || length(read_only) != 1L || is.na(read_only)) {
    .sg_abort("Provide a single logical value for {.arg read_only}.")
  }
  collect <- !read_only && !is.null(opts$training_pairs)
  if (collect) .sg_hitl_validate(opts$training_pairs)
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
    title = "segmantR", lang = "en",
    if (collect) shiny::tags$script(shiny::HTML("
      $(document).on('shiny:disconnected', function () {
        window.removeEventListener('beforeunload', warnBeforeLeaving);
      });
      function warnBeforeLeaving(event) {
        event.preventDefault();
        event.returnValue = true;
      }
      Shiny.addCustomMessageHandler('sg_unsaved', function (unsaved) {
        if (unsaved) window.addEventListener('beforeunload', warnBeforeLeaving);
        else window.removeEventListener('beforeunload', warnBeforeLeaving);
      });
    ")),
    shiny::tags$header(
      class = "cttir-hsi-bar",
      .cttir_brand_logo(height = 54, mode = "dark"),
      shiny::h1(class = "cttir-hsi-title", "segmantR"),
      shiny::span(class = "sg-purpose", "Cell segmentation and review"),
      if (read_only) shiny::strong(class = "sg-read-only", "Read only"),
      .sg_app_appearance()
    ),
    shiny::tags$main(
      class = "sg-layout",
      shiny::tags$aside(
        class = "sg-settings", `aria-label` = "Segmentation settings",
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Image"),
          if (!read_only) shiny::selectInput("example", "Example dataset",
            choices = c("Fluorescence nuclei" = "fluorescence_nuclei",
                        "H&E breast" = "he_breast",
                        "Four-channel multiplex" = "multiplex_4ch")),
          if (!collect && !read_only) shiny::conditionalPanel("output.unadded_review",
            shiny::checkboxInput("omit_review", "Discard this review when loading an example")
          ),
          if (!read_only) shiny::actionButton("load_example", "Load example"),
          shiny::uiOutput("channel_ui")
        ),
        if (!read_only) shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Protocol"),
          shiny::selectInput("protocol", "Segmentation protocol",
                             choices = choices, selected = default_protocol),
          shiny::textOutput("backend_status"),
          shiny::uiOutput("parameter_ui"),
          shiny::actionButton("run", "Run protocol")
        )
      ),
      shiny::div(
        class = "sg-inspection",
        shiny::div(
          class = "sg-status", role = "status", `aria-live` = "polite",
          `aria-atomic` = "true",
          shiny::icon("info-circle", `aria-hidden` = "true"),
          shiny::textOutput("message")
        ),
        shiny::conditionalPanel(
          "!output.has_image",
          shiny::div(
            class = "sg-panel sg-empty",
            shiny::icon("image", `aria-hidden` = "true"),
            shiny::h2(if (read_only) "No image loaded" else "Choose an image"),
            if (!read_only) shiny::p("Load an example to preview a channel and run a protocol."),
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
              if (!read_only) shiny::selectInput("cell_tool", "Cell annotation tool",
                c("Pan" = "pan", "Rectangle" = "rect", "Polygon" = "polygon",
                  "Freehand" = "freehand", "Circle" = "circle",
                  "Edit" = "edit", "Erase" = "erase"))
            )
          )
        ),
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Measurements"),
          shiny::p(class = "sg-hint", "Shows up to 10 rows after a protocol run."),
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
          if (!read_only) shiny::conditionalPanel("output.has_candidate",
            shiny::p(class = "sg-hint",
                     "Check the candidate against the image before accepting it."),
            shiny::conditionalPanel("output.two_masks",
              shiny::checkboxInput("confirm_overwrite",
                "Replace the reviewed mask (explicit overwrite)", value = FALSE)
            ),
            shiny::actionButton("accept", "Mark candidate as reviewed"),
            shiny::actionButton("discard", "Discard candidate")
          )
        ),
        if (collect) shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Training pairs"),
          shiny::textOutput("pair_counts"),
          shiny::p(class = "sg-hint",
            "Use the selected image channel. Keep each subject in one split."),
          shiny::conditionalPanel("output.has_image && !output.collected",
            shiny::textInput("subject_id", "Pseudonymous subject ID"),
            shiny::selectInput("split", "Data split",
              choices = c("Choose a split" = "", .sg_splits), selectize = FALSE),
            shiny::actionButton("add_pair", "Add reviewed image")
          ),
          shiny::conditionalPanel("output.collected",
            shiny::textOutput("collected_info"),
            shiny::conditionalPanel("output.unadded_review && !output.has_candidate",
              shiny::actionButton("replace_pair", "Replace collected review")
            )
          ),
          shiny::conditionalPanel("output.unadded_review",
            shiny::checkboxInput("omit_review",
              "Leave this review out if I change images or finish")
          ),
          shiny::conditionalPanel("output.has_image",
            shiny::actionButton("clear_image", "Clear image for next file")
          ),
          shiny::p(class = "sg-hint",
            "Pairs are held in memory. Finish before closing the session."),
          shiny::actionButton("finish_pairs", "Finish and return pairs to R")
        ),
        shiny::tags$section(
          class = "sg-panel",
          shiny::h2("Export"),
          shiny::conditionalPanel("output.two_masks",
            shiny::checkboxInput("export_candidate",
              "Export the current candidate instead of the reviewed mask")
          ),
          shiny::p(class = "sg-hint", shiny::textOutput("export_source", inline = TRUE)),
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
                shiny::tags$script(shiny::HTML("
                  $(document).on('change', '#masque_file', function () {
                    Shiny.setInputValue('masque_selecting', true, {priority: 'event'});
                  });
                  Shiny.addCustomMessageHandler('sg_clear_upload', function (clear) {
                    $('#masque_file').closest('.input-group').find('input[type=text]').val('');
                    $('#masque_file_progress').css('visibility', 'hidden');
                  });
                ")),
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
  # stopApp() returns a single collection and stops every session of the app.
  collecting <- FALSE
  server <- function(input, output, session) {
    if (collect) {
      if (collecting) {
        shiny::showModal(shiny::modalDialog(
          "Continue in the tab where you started collecting training pairs.",
          title = "Collection already open", footer = NULL))
        return(invisible(NULL))
      }
      collecting <<- TRUE
      session$onSessionEnded(function() collecting <<- FALSE)
    }
    rv <- shiny::reactiveValues(
      image = initial$image,
      candidate = initial$candidate,
      reviewed = initial$reviewed,
      run = NULL,
      training_pairs = if (collect) opts$training_pairs,
      pairs_changed = FALSE, omit = FALSE, use_candidate = FALSE,
      channel = .sg_app_channel(initial$image, initial$candidate %||% initial$reviewed,
                                if (collect) opts$training_pairs),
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

    shiny::observeEvent(input$channel, {
      ch <- input$channel
      rv$channel <- if (length(ch) == 1L && ch %in% seq_along(rv$image$channels)) {
        as.integer(ch)
      } else NA_integer_
    }, priority = 100)

    # A browser update is asynchronous. Revoke consent on the server as
    # soon as either mask changes, even before the checkbox is redrawn.
    overwrite_allowed <- shiny::reactiveVal(FALSE)
    reset_overwrite <- function() {
      overwrite_allowed(FALSE)
      rv$omit <- FALSE
      rv$use_candidate <- FALSE
      shiny::updateCheckboxInput(session, "omit_review", value = FALSE)
      shiny::updateCheckboxInput(session, "export_candidate", value = FALSE)
      shiny::updateCheckboxInput(session, "confirm_overwrite", value = FALSE)
    }
    shiny::observeEvent(input$confirm_overwrite, {
      overwrite_allowed(isTRUE(input$confirm_overwrite) &&
                          !is.null(rv$candidate) && !is.null(rv$reviewed))
    }, priority = 100)

    collected_pair <- shiny::reactive({
      if (is.null(rv$image) || !length(rv$training_pairs)) return(NULL)
      key <- .sg_masque_image_key(rv$image)
      for (p in rv$training_pairs) {
        if (identical(.sg_masque_image_key(p$image), key)) return(p)
      }
      NULL
    })
    unadded_review <- shiny::reactive({
      !is.null(rv$reviewed) && (is.null(collected_pair()) ||
        !identical(collected_pair()$annotation_revision, sg_mask_revision(rv$reviewed)))
    })
    shiny::observeEvent(input$omit_review, {
      rv$omit <- isTRUE(input$omit_review) && unadded_review()
    }, priority = 100)
    output$unadded_review <- unadded_review
    shiny::outputOptions(output, "unadded_review", suspendWhenHidden = FALSE)

    # An action submitted alongside new labels cannot approve unseen work.
    changed <- FALSE
    stage <- function(candidate, run = NULL) {
      rv$candidate <- candidate
      rv$run <- run
      reset_overwrite()
      changed <<- TRUE
      session$onFlushed(function() changed <<- FALSE)
    }

    clear_upload <- function() {
      if (!is.null(rv$upload)) session$sendCustomMessage("sg_clear_upload", TRUE)
      rv$upload <- NULL
    }

    select_mask_channel <- function(mask) {
      rv$channel <- .sg_app_channel(rv$image, mask, rv$training_pairs, rv$channel)
      shiny::updateSelectInput(session, "channel", selected = rv$channel)
    }

    set_image <- function(image) {
      clear_upload()
      if (!identical(rv$image, image)) {
        rv$channel <- .sg_app_channel(image, NULL, rv$training_pairs)
      }
      rv$image <- image
      rv$candidate <- NULL
      rv$reviewed <- NULL
      rv$run <- NULL
      reset_overwrite()
      if (collect) {
        rv$subject_id <- NULL
        rv$split <- NULL
        shiny::updateTextInput(session, "subject_id", value = "")
        shiny::updateSelectInput(session, "split", selected = "")
      }
    }

    can_leave <- function() {
      if (!is.null(rv$candidate)) {
        set_message("Review or discard the current candidate first.")
      } else if (unadded_review() && !rv$omit) {
        set_message(if (collect) "Collect the current review or explicitly leave it out first."
                    else "Confirm that loading the example may discard this review.")
      } else return(TRUE)
      FALSE
    }

    if (collect) {
      # Store each field separately. Old browser values must not carry over
      # while a reset for the next image is still in transit.
      shiny::observeEvent(input$subject_id, {
        rv$subject_id <- input$subject_id
      }, ignoreNULL = FALSE, priority = 100)
      shiny::observeEvent(input$split, {
        rv$split <- input$split
      }, ignoreNULL = FALSE, priority = 100)
      shiny::observe({
        unsaved <- rv$pairs_changed || !is.null(rv$candidate) || unadded_review()
        session$sendCustomMessage("sg_unsaved", unsaved)
      })
      output$collected <- shiny::reactive(!is.null(collected_pair()))
      shiny::outputOptions(output, "collected", suspendWhenHidden = FALSE)
      output$collected_info <- shiny::renderText({
        p <- collected_pair()
        shiny::req(p)
        paste("Collected for", p$subject_id, "in", p$split, "on",
              p$image$channels[p$channel], "(fixed).")
      })
      output$pair_counts <- shiny::renderText({
        assigned <- vapply(rv$training_pairs, `[[`, "", "split")
        totals <- table(factor(assigned, levels = .sg_splits))
        sprintf("Train %d | Validation %d | Test %d", totals[1L], totals[2L], totals[3L])
      })
      shiny::observeEvent(input$add_pair, {
        if (is.null(rv$image) || is.null(rv$reviewed) || !is.null(rv$candidate)) {
          return(set_message("Review the current image and resolve any candidate first."))
        }
        if (!is.null(collected_pair())) {
          return(set_message("This image is already in the collection."))
        }
        id <- rv$subject_id
        if (!is.character(id) || length(id) != 1L || is.na(id) || !nzchar(trimws(id)) ||
            length(rv$split) != 1L || !rv$split %in% .sg_splits) {
          return(set_message("Enter a pseudonymous subject ID and choose a split."))
        }
        ch <- rv$channel
        if (is.na(ch)) {
          return(set_message("Choose a valid image channel."))
        }
        pairs <- run_guarded(sg_hitl_add(rv$training_pairs, rv$image, rv$reviewed,
                                         trimws(id), rv$split, channel = as.integer(ch)))
        if (is.null(pairs)) return()
        rv$training_pairs <- pairs
        rv$pairs_changed <- TRUE
        set_message("Reviewed image added. Finish to return the collection to R.")
      }, priority = -1)
      shiny::observeEvent(input$replace_pair, {
        old <- collected_pair()
        if (is.null(old) || !unadded_review() || !is.null(rv$candidate)) {
          return(set_message("Review the correction before replacing a collected review."))
        }
        if (!identical(rv$channel, old$channel)) {
          return(set_message("Select the originally collected channel before replacing."))
        }
        pairs <- run_guarded(sg_hitl_replace(rv$training_pairs, rv$image, rv$reviewed,
                                             expected_revision = old$annotation_revision))
        if (is.null(pairs)) return()
        rv$training_pairs <- pairs
        rv$pairs_changed <- TRUE
        set_message("Updated the collected review. Subject, split and channel are unchanged.")
      }, priority = -1)
      shiny::observeEvent(input$clear_image, {
        if (!can_leave()) return()
        set_image(NULL)
        set_message("Ready for the next image. Collected pairs are unchanged.")
      })
      shiny::observeEvent(input$finish_pairs, {
        if (!can_leave()) return()
        if (!length(rv$training_pairs)) return(set_message("Add a reviewed image first."))
        .sg_app_return_pairs(rv$training_pairs)
      }, priority = -2)
    }

    shiny::observeEvent(input$load_example, {
      if (read_only) return(set_message("The app is read-only."))
      if (!can_leave()) return()
      if (length(input$example) != 1L ||
          !input$example %in% c("he_breast", "fluorescence_nuclei", "multiplex_4ch")) {
        return(set_message("Choose an example dataset."))
      }
      set_image(sg_example_image(input$example))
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
        choices = stats::setNames(seq_along(ch), ch), selected = shiny::isolate(rv$channel)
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
      if ("channel" %in% pnames) {
        out$channel <- rv$channel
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
      if (!is.null(rv$candidate)) {
        return(set_message("Review or discard the current candidate before a new run."))
      }
      if (is.na(rv$channel)) return(set_message("Choose a valid image channel."))
      params <- collect_params()
      run <- run_guarded(do.call(sg_protocol_run, c(
        list(image = rv$image, protocol = input$protocol), params,
        list(output = "run")
      )))
      if (is.null(run)) return()
      if (!identical(run$record$status, "succeeded")) {
        set_message(paste0("Run ", run$record$status, ": ",
                           run$record$error$message %||% ""))
        return()
      }
      cand <- run$mask
      if (.sg_review(cand)$status == "draft") {
        cand <- sg_stage_mask(cand, source = paste(input$protocol, "app run"))
      }
      stage(cand, run)
      set_message(sprintf("%s: %d object(s) staged for review (revision %s).",
                          input$protocol, run$record$outputs$mask$label_count,
                          substr(run$record$outputs$mask$revision, 1, 19)))
    })

    shiny::observeEvent(input$accept, {
      if (read_only) {
        set_message("The app is read-only.")
        return()
      }
      if (changed) return(set_message("Inspect the new candidate before accepting it."))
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
    }, priority = -0.5)

    shiny::observeEvent(input$discard, {
      if (read_only) return(set_message("The app is read-only."))
      if (changed || is.null(rv$candidate)) return()
      rv$candidate <- NULL
      rv$run <- NULL
      reset_overwrite()
      if (!is.null(rv$reviewed)) select_mask_channel(rv$reviewed)
      set_message("Candidate discarded. Reviewed data unchanged.")
    }, priority = -0.5)

    output$review_status <- shiny::renderText({
      rev <- if (is.null(rv$reviewed)) "none" else
        substr(sg_mask_revision(rv$reviewed), 1, 19)
      cand <- if (is.null(rv$candidate)) "none" else
        paste(.sg_review(rv$candidate)$status,
              substr(sg_mask_revision(rv$candidate), 1, 19))
      paste0("Reviewed: ", rev, "\nCandidate: ", cand)
    })

    output$overlay <- shiny::renderPlot({
      shiny::req(rv$image)
      mask <- rv$candidate %||% rv$reviewed
      shiny::req(!is.na(rv$channel))
      ch <- rv$channel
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
        mask <- .sg_app_display_mask(rv$image, mask)
        list(image = rv$image, mask = mask, revision = sg_mask_revision(mask))
      })
      output$cell_canvas <- renderSgCanvas({
        x <- canvas_state()
        shiny::req(!is.na(rv$channel))
        sg_canvas(x$image, x$mask, channel = rv$channel,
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
          stage(result)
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

    # A failed or pending upload leaves Shiny's previous file input intact.
    if (masque_available && !read_only) {
      shiny::observeEvent(input$masque_selecting, { rv$upload <- NULL }, priority = 110)
      shiny::observeEvent(input$masque_file, {
        rv$upload <- input$masque_file
      }, priority = 100)
    }
    import_masque <- function(replace) {
      if (read_only) return(set_message("The app is read-only."))
      if (!masque_available) return(set_message(masque_help))
      upload <- rv$upload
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
      read_return <- function(source) tryCatch(
        sg_import_masque(upload$datapath, image = rv$image, mask = source),
        error = function(e) NULL
      )
      result <- read_return(mask)
      if (is.null(result) && replace && !is.null(rv$reviewed)) {
        result <- read_return(rv$candidate)
      }
      if (is.null(result)) {
        return(set_message(paste(
          "Cannot import Masque. Check the file and the original image and mask.",
          "Standalone files require an empty session."
        )))
      }
      if (is.null(rv$image)) set_image(result$image)
      clear_upload()
      stage(result$mask)
      select_mask_channel(rv$candidate)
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

    two_masks <- shiny::reactive(!is.null(rv$candidate) && !is.null(rv$reviewed))
    output$two_masks <- two_masks
    shiny::outputOptions(output, "two_masks", suspendWhenHidden = FALSE)
    shiny::observeEvent(input$export_candidate, {
      rv$use_candidate <- isTRUE(input$export_candidate) && two_masks()
    }, priority = 100)
    export_mask <- shiny::reactive({
      if (rv$use_candidate || is.null(rv$reviewed)) rv$candidate else rv$reviewed
    })
    export_layer <- shiny::reactive({
      if (is.null(export_mask())) "a blank mask"
      else if (rv$use_candidate || is.null(rv$reviewed)) "the current candidate"
      else "the reviewed mask"
    })
    output$export_source <- shiny::renderText({
      if (is.null(export_mask())) "Create a mask before exporting a bundle."
      else paste0("Both downloads use ", export_layer(), ".")
    })
    output$masque_source <- shiny::renderText({
      paste0("Export the selected channel with ", export_layer(), ".")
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
          sg_export_masque(rv$image, export_mask(), path, channels = rv$channel)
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
        mask <- export_mask()
        if (is.null(mask)) {
          stop("Nothing to export.")
        }
        dir <- tempfile("sg_app_export_")
        on.exit(unlink(dir, recursive = TRUE), add = TRUE)
        sg_export_interchange(list(image = rv$image, mask = mask,
                                   run = if (rv$use_candidate || is.null(rv$reviewed)) rv$run),
                              dir, image = NULL)
        .sg_zip_dir(dir, file)
      }
    )
  }
  shiny::shinyApp(ui, server)
}

.sg_app_return_pairs <- function(pairs) shiny::stopApp(pairs)

# Appearance preferences are browser-local and independent of the Shiny session.
.sg_app_appearance <- function() {
  shiny::tags$details(
    class = "sg-appearance",
    shiny::tags$summary(
      shiny::icon("cog", `aria-hidden` = "true"), "Appearance"
    ),
    shiny::div(
      class = "sg-preferences",
      shiny::tags$label(
        "Mode",
        shiny::tags$select(
          shiny::tags$option(value = "system", "System"),
          shiny::tags$option(value = "light", "Light"),
          shiny::tags$option(value = "dark", "Dark")
        )
      ),
      shiny::tags$fieldset(
        shiny::tags$legend("Accent colour"),
        shiny::div(class = "sg-swatches",
          shiny::tags$label(
            class = "sg-custom",
            shiny::tags$input(type = "color", value = "#1e7e34"),
            "Custom"
          )
        )
      )
    ),
    shiny::tags$script(shiny::HTML(.cttir_brand_text("appearance.js")))
  )
}

# Bind an unassigned mask for the canvas only. The original source record
# must remain unchanged so a linked tablet return can still be checked.
.sg_app_display_mask <- function(image, mask) {
  if (is.null(mask$image_id)) mask$image_id <- image$id
  mask
}

.sg_app_channel <- function(image, mask, pairs, current = NULL) {
  channels <- image$channels
  target <- which(channels %in% mask$provenance$hitl$channel)
  if (length(target) == 1L) return(target)
  preview <- mask$provenance$masque$channels
  if (length(preview) == 1L && preview %in% seq_along(channels)) return(as.integer(preview))
  if (length(current) == 1L && current %in% seq_along(channels)) return(current)
  if (length(pairs)) {
    pair <- pairs[[1L]]
    target <- which(channels == pair$image$channels[pair$channel])
    if (length(target) == 1L) return(target)
  }
  1L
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
