# All paths within a Masque archive are fixed. Read entries by name with
# explicit bounds and never extract user-supplied paths.
.sg_masque_write <- function(path, manifest, preview, raster) {
  root <- tempfile("sg-masque-")
  dir.create(root, mode = "0700")
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  jsonlite::write_json(manifest, file.path(root, "manifest.json"),
                       auto_unbox = TRUE, digits = NA)
  writeBin(preview, file.path(root, "image.png"))
  writeBin(raster, file.path(root, "labels.bin"))
  archive <- file.path(root, "document.zip")
  zip::zipr(archive, c("manifest.json", "image.png", "labels.bin"), root = root)
  bytes <- readBin(archive, "raw", n = file.size(archive))
  target <- file(path, "wxb", raw = TRUE)
  complete <- FALSE
  on.exit(if (!complete) unlink(path, expand = FALSE), add = TRUE)
  tryCatch(writeBin(bytes, target), finally = close(target))
  complete <- TRUE
}

.sg_masque_manifest <- function(bytes, snapshot) {
  text <- rawToChar(bytes)
  Encoding(text) <- "UTF-8"
  if (!validUTF8(text)) .sg_masque_invalid()
  meta <- jsonlite::parse_json(text, simplifyVector = FALSE)
  required <- c("format", "name", "width", "height", "next_id", "reviewed",
                "image_sha256", "labels_sha256")
  if (snapshot) required <- c(required, "reviewed_sha256")
  fields <- names(meta)
  if (anyDuplicated(fields) || !all(required %in% fields) ||
      !all(fields %in% c(required, "source")) ||
      !identical(meta$format, "etabli-masque-v1") ||
      !.sg_masque_name(meta$name) || !.sg_masque_count(meta$next_id, 2^31) ||
      !is.logical(meta$reviewed) || length(meta$reviewed) != 1L ||
      is.na(meta$reviewed) || (snapshot && meta$reviewed)) {
    .sg_masque_invalid("Invalid Masque manifest or review state.")
  }
  .sg_masque_dimensions(meta$width, meta$height)
  source <- meta[["source"]]
  if (!is.null(source)) {
    sha <- function(x) .sg_masque_string(x) && grepl("^[0-9a-f]{64}$", x)
    if (length(source) != 4L ||
        !setequal(names(source), c("image", "mask", "revision", "channels")) ||
        !sha(source$image) || !sha(source$mask) ||
        !.sg_masque_string(source$revision) ||
        !grepl("^sha256:[0-9a-f]{64}$", source$revision) ||
        !is.list(source$channels) || !is.null(names(source$channels)) ||
        !length(source$channels) %in% c(1L, 3L) ||
        !all(vapply(source$channels, .sg_masque_count, logical(1),
                    limit = .Machine$integer.max))) {
      .sg_masque_invalid("Invalid Masque source reference.")
    }
    meta$source$channels <- lapply(source$channels, as.integer)
  }
  meta
}

.sg_masque_png <- function(bytes, width, height) {
  # Verify the IHDR dimensions before allowing the decoder to allocate.
  if (length(bytes) < 33L ||
      !identical(bytes[1:8], as.raw(c(137, 80, 78, 71, 13, 10, 26, 10))) ||
      !identical(bytes[9:16], c(as.raw(c(0, 0, 0, 13)), charToRaw("IHDR"))) ||
      !identical(readBin(bytes[17:24], "integer", n = 2L, size = 4L, endian = "big"),
                 as.integer(c(width, height))) ||
      bytes[25L] != as.raw(8) || !as.integer(bytes[26L]) %in% c(0L, 2L, 6L)) {
    .sg_masque_invalid("Invalid preview format or dimensions.")
  }
  # libpng would silently read just the first frame of an animated PNG.
  # Walk chunk headers only, without interpreting compressed image data.
  type <- ""
  i <- 34L
  while (i + 11L <= length(bytes)) {
    size <- readBin(bytes[i + 0:3], "integer", n = 1L, size = 4L, endian = "big")
    if (is.na(size) || size < 0L || size > length(bytes) - i - 11L) {
      .sg_masque_invalid("Invalid PNG chunk length.")
    }
    type <- rawToChar(bytes[i + 4:7])
    if (type %in% c("acTL", "fcTL", "fdAT", "tRNS")) {
      .sg_masque_invalid("Expected a single opaque preview.")
    }
    i <- i + size + 12L
    if (type == "IEND") break
  }
  if (i != length(bytes) + 1L || type != "IEND") .sg_masque_invalid()
  pixels <- png::readPNG(bytes)
  if (length(dim(pixels)) == 3L && dim(pixels)[3L] == 4L) {
    if (any(pixels[, , 4L] != 1)) .sg_masque_invalid("The preview must be opaque.")
    pixels <- pixels[, , 1:3, drop = FALSE]
  }
  if (!is.matrix(pixels) && dim(pixels)[3L] != 3L) .sg_masque_invalid()
  pixels
}

.sg_masque_read <- function(path) {
  entries <- zip::zip_list(path)
  limits <- c(manifest.json = 1, image.png = 20, labels.bin = 16, reviewed.bin = 16)
  files <- entries$filename
  sizes <- entries$uncompressed_size
  if (anyDuplicated(files) || !all(files %in% names(limits)) ||
      !all(names(limits)[1:3] %in% files) || any(entries$type != "file") ||
      any(entries$encryption != "none") ||
      any(sizes <= 0 | sizes > limits[files] * 2^20)) {
    .sg_masque_invalid("Unexpected Masque archive contents.")
  }
  read_entry <- function(file, sha = NULL) {
    size <- sizes[match(file, files)]
    con <- unz(path, file, open = "rb")
    on.exit(close(con))
    bytes <- readBin(con, "raw", n = size + 1L)
    if (length(bytes) != size ||
        (file != "manifest.json" && !identical(.sg_sha256(bytes), sha))) {
      .sg_masque_invalid("Masque entry length or checksum mismatch.")
    }
    bytes
  }
  snapshot <- "reviewed.bin" %in% files
  meta <- .sg_masque_manifest(read_entry("manifest.json"), snapshot)
  preview <- .sg_masque_png(read_entry("image.png", meta$image_sha256),
                            meta$width, meta$height)
  plane <- function(file, sha) {
    bytes <- read_entry(file, sha)
    count <- meta$width * meta$height
    if (length(bytes) != 4 * count) .sg_masque_invalid("Wrong label raster size.")
    data <- readBin(bytes, "integer", n = count, size = 4L, endian = "little")
    labels <- matrix(data, meta$height, meta$width, byrow = TRUE)
    ids <- .sg_masque_ids(labels)
    if (max(labels) >= meta$next_id) .sg_masque_invalid("Invalid next object number.")
    list(labels = labels, ids = ids, sha = sha)
  }
  list(manifest = meta, preview = preview,
       active = plane("labels.bin", meta$labels_sha256),
       snapshot = if (snapshot) plane("reviewed.bin", meta$reviewed_sha256))
}
