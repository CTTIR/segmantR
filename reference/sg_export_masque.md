# Exchange an image and instance mask with Masque

Write a single plane for offline editing on a tablet and stage its
return. The file contains an 8-bit PNG preview at the original array
dimensions, exact integer labels and a manifest. The original
measurements, calibration, review history and legend stay in R. The
optional packages `png` and `zip` (version 3.0.0 or later) are required.

## Usage

``` r
sg_export_masque(
  image,
  mask = NULL,
  path,
  name = "Segmentation",
  channels = 1L
)

sg_import_masque(path, image = NULL, mask = NULL)
```

## Arguments

- image:

  An `sg_image`. On return supply the original image, including all
  channels. Omit only for a file created independently on the tablet.

- mask:

  An instance `sg_mask` in the same frame and plane. Use `NULL` to start
  with a blank mask. On return supply the same mask used for export.

- path:

  Local path to a `.masque` file. Export requires a new file.

- name:

  Display name to include in the file, up to 160 UTF-8 bytes. Use a name
  that contains no sensitive information.

- channels:

  One or three one-based channel indices for a greyscale or RGB preview,
  in display order. Values outside the unit interval trigger a joint
  linear rescaling of the selected channels. A constant outside that
  interval produces a black preview.

## Value

`sg_export_masque()` returns `path` invisibly. `sg_import_masque()`
returns a list with `image`, the staged `mask`, the display `name`, a
logical `reviewed_on_device` and `snapshot`. The snapshot is a
separately staged earlier device review if included in a draft, or
`NULL`. The inputs are unchanged.

## Details

Keep the R originals. A linked file is checked against the source
pixels, frame, mask revision, legend and review record before staging.
Surviving labels retain their object IDs and classes. Newly allocated
labels receive new IDs and no class. Recompute measurements after
editing the geometry. Changes to review state on the tablet never confer
reviewed status in R.

A file created from an independent PNG or JPEG has no R source. Import
it with `sg_import_masque(path)` to use the preview as an uncalibrated
image. Files are unencrypted. Checksums detect corruption but do not
authenticate the person returning the file.

The `etabli-masque-v1` format permits up to 4,194,304 pixels, 8,192 per
side and 50,000 objects. Each positive integer must identify a single
four-connected component. Zero is background. Missing support and
non-finite preview values are rejected. For the neutral interchange
format use
[`sg_export_interchange()`](https://cttir.github.io/segmantR/reference/sg_export_interchange.md)
and
[`sg_import_interchange()`](https://cttir.github.io/segmantR/reference/sg_import_interchange.md).

## See also

[`sg_mask_status()`](https://cttir.github.io/segmantR/reference/sg_mask_status.md),
[`sg_review_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md),
[`sg_replace_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md),
[`sg_app()`](https://cttir.github.io/segmantR/reference/sg_app.md)

## Examples

``` r
if (requireNamespace("png", quietly = TRUE) &&
    requireNamespace("zip", quietly = TRUE) &&
    utils::packageVersion("zip") >= "3.0.0") {
  image <- sg_example_image("fluorescence_nuclei")
  original <- sg_segment_threshold(image, min_area = 5L)
  path <- tempfile(fileext = ".masque")
  sg_export_masque(image, original, path, name = "Nuclei")
  back <- sg_import_masque(path, image, original)
  sg_mask_status(back$mask)$status
  unlink(path)
}
#> ℹ Threshold applied using "otsu" method.
#> ✔ Segmented 8 objects via threshold (otsu).
```
