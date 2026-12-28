# Build the segmantR Shiny application

Returns a `shiny.appobj` built from package code, with explicit input
objects instead of global options. The app offers image/channel/band
selection, a protocol picker with a parameter form generated from the
protocol registry, mask overlay, backend status for optional DNN
protocols, a staged/reviewed workflow with explicit overwrite
confirmation, and export of a neutral interchange bundle.

## Usage

``` r
sg_app(input = NULL, state = NULL, control = "off", ...)
```

## Arguments

- input:

  `NULL`, an `sg_image`, an `sg_mask`, a list with `image` and/or
  `mask`, or the path of an interchange bundle (imported as staged).

- state:

  Optional list with initial `protocol` (id) and `parameters` (named
  list of overrides).

- control:

  `"off"`. The local control service (`segmantR-control-v1`) is planned
  and not implemented; other values signal an `sg_capability_error`.

- ...:

  Options: `read_only` (logical, prevents changes to the workspace but
  allows downloads) and `training_pairs` (`NULL` by default,
  [`list()`](https://rdrr.io/r/base/list.html) to start collecting or a
  list from
  [`sg_hitl_add()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  to resume). Collection controls are unavailable in read-only mode.

## Value

A `shiny.appobj`.

## Details

With the optional packages `png` and `zip` (3.0.0 or later), the Masque
panel exports the selected channel and the reviewed mask, falling back
to the current candidate or an empty mask. When both masks exist, you
can explicitly select the candidate for either export. Keep the same
image and source mask open for a return. A staged candidate must be
reviewed or discarded before a new protocol run or image change. To
import a standalone tablet document, start with an empty workspace.
Every import is staged for review, including masks reviewed on the
tablet. The app respects the existing Shiny upload limit.

To collect reviewed training pairs, use a dedicated single-user session
with `pairs <- shiny::runApp(sg_app(training_pairs = list()))`. Select
the image channel, review the mask and assign a pseudonymous subject ID
and split before adding each image. For a corrected review of a
collected image, **Replace collected review** uses
[`sg_hitl_replace()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
to keep the original subject, split and channel. Clear the image to open
another tablet file. Only one browser session can collect at a time.
**Finish and return pairs to R** stops the whole app and returns the
collection to the caller. Save the pairs in R before training with
[`sg_hitl_train()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md).
Closing the browser does not save the collection.

## See also

[`sg_run_app()`](https://cttir.github.io/segmantR/reference/sg_run_app.md),
[`sg_export_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md),
[`sg_import_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md),
[`sg_control_capabilities()`](https://cttir.github.io/segmantR/reference/sg_control_capabilities.md)

## Examples

``` r
app <- sg_app(list(image = sg_example_image("fluorescence_nuclei")))
class(app)
#> [1] "shiny.appobj"
if (interactive()) {
  shiny::runApp(app)
}
```
