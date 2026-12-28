# The path stored in a card is relative to the ZIP root (embedded) or to
# the directory containing the ZIP (external). Keep nested paths intact.
.sg_weight_files <- function(src, root) {
  .sg_check_relpath(root)
  is_dir <- dir.exists(src)
  base <- if (is_dir) src else dirname(src)
  rel <- if (is_dir) .sg_list_rel_files(src) else basename(src)
  rel <- rel[!grepl("(^|/)\\.", rel)]
  if (!length(rel)) {
    .sg_abort("The model directory contains no weights.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  full <- vapply(rel, function(r) .sg_check_regular_file(base, r),
                 character(1), USE.NAMES = FALSE)
  sizes <- file.size(full)
  if (anyNA(sizes) || !any(sizes > 0) || !all(utils::file_test("-f", full))) {
    .sg_abort("Expected readable model weight files.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  paths <- if (is_dir) file.path(root, rel) else root
  hashes <- .sg_sha256_file(full)
  entries <- lapply(seq_along(paths), function(i) {
    list(path = paths[i], size_bytes = .sg_json_int(sizes[i]), sha256 = hashes[i])
  })
  list(rel = rel, paths = paths, full = full, entries = entries, hashes = hashes)
}

.sg_bundle_source <- function(model, path, embedded) {
  src <- model$model_path
  if (is.na(src) || !nzchar(src) || !file.exists(src)) {
    .sg_abort("Model weights are missing.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  src <- normalizePath(src, winslash = "/", mustWork = TRUE)
  if (identical(src, path) || (dir.exists(src) && startsWith(path, paste0(src, "/")))) {
    .sg_abort("Choose an archive destination outside the source weights.",
              class = "sg_conflict_error", code = "DESTINATION_EXISTS")
  }
  .sg_require_model_content(model)
  if (embedded) {
    root <- if (dir.exists(src)) "weights" else file.path("weights", basename(src))
  } else {
    prefix <- paste0(dirname(path), "/")
    if (!startsWith(src, prefix)) {
      .sg_abort("External weights must be inside the archive's parent directory.")
    }
    root <- substring(src, nchar(prefix) + 1L)
  }
  root
}

.sg_restore_weights <- function(card, archive, extraction) {
  w <- card$weights
  valid <- is.list(w) && is.list(w$files) && length(w$files) &&
    all(vapply(w$files, function(f) {
      is.list(f) && is.character(f$path) && length(f$path) == 1L &&
        is.character(f$sha256) && length(f$sha256) == 1L &&
        grepl("^[0-9a-f]{64}$", f$sha256)
    }, logical(1)))
  if (!isTRUE(valid)) {
    .sg_abort("Model card weights section is malformed.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  embedded <- isTRUE(w$embedded)
  base <- if (embedded) extraction else dirname(normalizePath(archive, winslash = "/"))
  # Older cards kept all embedded files under weights/ and referenced
  # external weights through one child of the archive directory.
  root <- card$extensions$weight_root %||% if (embedded) "weights" else
    strsplit(w$files[[1L]]$path, "/", fixed = TRUE)[[1L]][1L]
  src <- .sg_resolve_in_root(base, root)
  files <- .sg_weight_files(src, root)
  calculated <- .sg_digest_json(files$entries)
  if (!identical(calculated, .sg_digest_json(w$files)) ||
      (!is.null(w$digest) && !identical(calculated, w$digest))) {
    .sg_abort("Model files do not match the recorded weights.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  src
}

.sg_require_model_content <- function(model) {
  if (!is.null(model$content_digest) &&
      !identical(model$content_digest, .sg_model_files_digest(model$model_path))) {
    .sg_abort("Model files changed after fitting or loading.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  invisible(TRUE)
}

# Publish only a complete archive. A failed ZIP writer or an invalid
# destination leaves the previous archive untouched.
.sg_save_bundle <- function(staging, path, overwrite) {
  tmp <- tempfile(".sg-bundle-", tmpdir = dirname(path), fileext = ".zip")
  on.exit(unlink(tmp, expand = FALSE))
  .sg_zip_dir(staging, tmp)
  listing <- utils::unzip(tmp, list = TRUE)
  .sg_check_archive_listing(listing)
  expected <- .sg_list_rel_files(staging)
  if (!setequal(expected, listing$Name[!endsWith(listing$Name, "/")]) ||
      any(listing$Length[match(expected, listing$Name)] !=
          file.size(file.path(staging, expected)))) {
    .sg_abort("The newly written archive is incomplete.",
              class = "sg_integrity_error", code = "INTEGRITY_MISMATCH")
  }
  if (!overwrite) {
    # A same-volume hard link publishes the staged file without replacing
    # another session's archive. Some removable volumes lack hard links.
    if (isTRUE(suppressWarnings(file.link(tmp, path)))) return(invisible(path))
    if (file.exists(path) || isTRUE(nzchar(Sys.readlink(path), keepNA = TRUE))) {
      .sg_abort("Destination already exists.",
                class = "sg_conflict_error", code = "DESTINATION_EXISTS")
    }
  }
  if (!file.rename(tmp, path)) .sg_abort("Could not save the model archive.")
}
