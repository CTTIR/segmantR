# segmantR <picture class="cttir-readme-logo"><source class="cttir-logo-dark-source" media="(prefers-color-scheme: dark)" srcset="man/figures/logo-with-name-dark.png" /><img src="man/figures/logo-with-name.png" align="right" alt="segmantR logo" width="120" height="139" /></picture>

<!-- badges: start -->
[![R-CMD-check](https://github.com/CTTIR/segmantR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/segmantR/actions/workflows/R-CMD-check.yaml)
[![pkgdown](https://github.com/CTTIR/segmantR/actions/workflows/pkgdown.yaml/badge.svg)](https://cttir.github.io/segmantR/)
[![Codecov test coverage](https://codecov.io/gh/CTTIR/segmantR/branch/main/graph/badge.svg)](https://app.codecov.io/gh/CTTIR/segmantR?branch=main)
[![License: MIT](https://img.shields.io/badge/license-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Lifecycle: stable](https://img.shields.io/badge/lifecycle-stable-brightgreen.svg)](https://lifecycle.r-lib.org/articles/stages.html#stable)
<!-- badges: end -->

Zenodo DOI reserved for the release: `10.5281/zenodo.21889962` (not yet published).

[CTTIR](https://cttir.github.io/website/) · [Hyperspectral imaging](https://cttir.github.io/website/projects/hsi-tissue-characterization/) · [hyperloom](https://github.com/CTTIR/hyperloom)

segmantR segments microscopy images, records reproducible segmentation protocols,
and exchanges masks and measurements with downstream tools. The core threshold
and watershed workflows use R; optional external engines require their own
runtimes and model validation.

## Installation

segmantR is not on CRAN yet. Install it from GitHub:

```r
# install.packages("pak")
pak::pak("CTTIR/segmantR")
```

See the declared R and package requirements in [DESCRIPTION](https://github.com/CTTIR/segmantR/blob/main/DESCRIPTION).
Installing the R package does not install Python engines or download models.

## Quickstart

Run a threshold protocol on synthetic fluorescence nuclei. Compare the
outlines with the image before deciding whether to keep the mask.

```r
library(segmantR)
img <- sg_example_image("fluorescence_nuclei")
run <- sg_protocol_run(img, "threshold.otsu.v1", min_area = 5L, output = "run")
sg_plot_overlay(img, run$mask)
if (interactive()) sg_run_app(image = img, mask = run$mask)
```

Install `htmlwidgets` and `magick` to edit boundaries on the canvas.
**Mark candidate as reviewed** records a review. A new run creates a
candidate while preserving the previous review. Export uses the reviewed
mask when available.

## Guides

| Guide | What you will learn |
| --- | --- |
| [First segmentation](https://github.com/CTTIR/segmantR/blob/main/vignettes/segmantR.Rmd) | Check overlap under partial coverage and catch edits made during review. |
| [Protocols and exchange](https://github.com/CTTIR/segmantR/blob/main/vignettes/protocols-and-interop.Rmd) | Carry a spectral frame through watershed segmentation, inspect exclusions and verify a bundle. |
| [Video workflows](https://github.com/CTTIR/hypervideoR/blob/main/vignettes/hypervideoR.Rmd) | Keep original slots, validity and timing with image windows. |

For a TIVITA scan or a Cubert frame, `sg_from_hsi_block()` accepts one
selected slot from a checked spectral block. Keep the validity mask and
source grid with the result. `sg_instance_proposals()` returns per-frame
instance labels for review. Validate the method on your image type before
using those labels as cell counts.

## Edit a mask on iPad

Install `png` and `zip` (version 3.0.0 or later). In `sg_app()`, use the
**Masque** panel to download a working copy. Keep the original image and
mask open, edit the file in Masque and upload the returned file for review.

The same steps work in R with the image and mask from the example above.

```r
sg_export_masque(img, run$mask, "nuclei.masque", name = "Nuclei")
# Save the edited file from Masque as nuclei-edited.masque.
back <- sg_import_masque("nuclei-edited.masque", img, run$mask)
sg_plot_overlay(back$image, back$mask)
sg_mask_status(back$mask)$status  # "staged"
```

The file contains an 8-bit preview and exact instance labels. Keep the
originals in R for measurements and to verify the return. For a photo
first opened on the tablet, use `sg_import_masque("photo.masque")` or
upload the file in an empty app session. Masque files are unencrypted.

## Train StarDist from reviewed masks

To start with fluorescent nuclei before collecting any local labels, choose
the nuclear channel explicitly. StarDist may download pretrained weights on
first use. Keep the original objects for importing the tablet return.

```r
proposal <- sg_hitl_propose("2D_versatile_fluo", img, channel = 1L,
                            path = "first.masque")
saveRDS(list(image = img, mask = proposal), "first-source.rds")
# After editing first.masque on the tablet
back <- sg_import_masque("first-edited.masque", img, proposal)
```

Open a dedicated Shiny session with the returned candidate. Inspect the
overlay, correct it and select **Mark candidate as reviewed**. Choose the
input channel, enter a pseudonymous subject ID and assign the subject to
a split. Use **Add reviewed image**, then **Finish and return pairs to R**.
Resume with the returned list for the next field. If a reviewed field
needs a correction, reopen it with the collection and use **Replace
collected review**. Keep the earlier collection as a separate file.

```r
pairs <- list()
pairs <- shiny::runApp(sg_app(back, training_pairs = pairs))
saveRDS(pairs, "reviews-01.rds")
```

Collect separate training and validation subjects before fitting. Keep
test subjects apart for the final evaluation. The model learns from the
selected channel of the original images. Use the same channel name, pixel
scale and intensity convention in every round.
To fine-tune the fluorescence model, set `base_model = "2D_versatile_fluo"`
in `sg_hitl_train()`. The default starts a new network.

```r
dataset <- sg_hitl_prepare(pairs, tile_size = 64L)
dataset$manifest$split$tile_counts
# Requires Python with StarDist and TensorFlow.
fit <- sg_hitl_train(pairs, save_path = "round-01", n_epochs = 20L)
sg_package_model(fit, "round-01.segmantR", overwrite = FALSE)
proposal <- sg_hitl_propose(fit, next_image, path = "next.masque")
saveRDS(list(image = next_image, mask = proposal), "next-source.rds")
```

Open `next.masque` on iPad. After editing, import the return with
`sg_import_masque("edited.masque", next_image, proposal)` and inspect the
candidate in the next session. Predictions and tablet reviews always
require a separate review in R. See the [worked example](vignettes/protocols-and-interop.Rmd)
for the full cycle.

## Reproducible protocols and exchange

Besides the direct segmentation functions (`sg_segment_threshold()`,
`sg_segment_watershed()`, `sg_segment_propagate()` and the optional
Cellpose, StarDist and Mesmer wrappers), segmantR provides:

* **Versioned declarative protocols** (`segmantR-protocol-v1`):
  `threshold.otsu.v1`, `threshold.adaptive.v1`, `threshold.triangle.v1`,
  `watershed.distance.v1`, `watershed.h_minima.v1`, `propagate.voronoi.v1`,
  `postprocess.label-cleanup.v1` and the optional `stardist.2d.v1`,
  `cellpose.2d.v1`, `mesmer.2d.v1`. Parameters are whitelisted and every run
  records the exact delegate call.
* **A neutral interchange format** (`segmantR-interchange-v1`): JSON
  manifests, exact integer label TIFF, pixel-edge GeoJSON with stable object
  ids, measurement tables with explicit special values, and SHA-256
  inventories. Imports are staged; reviewed masks are protected.
* **Training datasets and model bundles** with grouped, leakage-free splits,
  model cards, runtime descriptions and checksums.
* **QuPath programs**: readable Groovy templates driven by `run.json` for the
  Script Editor and `QuPath script`, and a StarDist parameter adapter.

Continue with the run from the quickstart to verify its exported files.

```r
bundle <- sg_export_interchange(run, tempfile("bundle"), image = img)
back <- sg_import_interchange(bundle$path, expected_digest = bundle$bundle_digest)
sg_mask_status(back$mask)$status  # "staged"
```

The core runs without Python, QuPath or EBImage; optional backends are
checked when used. Current capability status:

| Contract | Status |
|---|---|
| Neutral files and inventories (I0) | supported |
| Protocols and run envelopes (I1) | supported |
| Model bundles, training datasets | supported |
| QuPath programs, StarDist in QuPath | planned (headless runs verified with QuPath 0.7.0 and StarDist extension 0.6.0; no partner consumer yet) |
| Local control service | planned |

See `vignette("protocols-and-interop", package = "segmantR")` and
`system.file("interop", "INTEROP.md", package = "segmantR")`.

## Citation

If you use this software, please cite it as:

> Heller, R. (2026). *segmantR: Cell Segmentation for Histology with Human-in-the-Loop Training* (Version 0.3.0) [Computer software]. https://github.com/CTTIR/segmantR

## Documentation and support

Start with the [protocols and interoperability vignette](https://github.com/CTTIR/segmantR/blob/main/vignettes/protocols-and-interop.Rmd)
or `vignette("protocols-and-interop", package = "segmantR")`.
Use `help(package = "segmantR")` for the API and
<https://github.com/CTTIR/segmantR/issues> for reproducible bug reports.
The package is MIT licensed; see [LICENSE](https://github.com/CTTIR/segmantR/blob/main/LICENSE).

## Use of LLM tools

Where applicable, LLM tools were used for narrowly defined, non-authorial tasks:
copyediting, prose refinement, Markdown/LaTeX formatting, boilerplate scaffolding
(such as CI configurations and build scripts), and code refactoring. Tools included
[Chat AI](https://kisski.gwdg.de/leistungen/2-02-llm-service/), the KISSKI
(GWDG) service, and self-hosted **Mistral Small (24B, Apache-2.0)** served through
a local **vLLM architecture** on an Ubuntu Linux workstation with Intel
processors and NVIDIA GPUs. Self-hosted use also includes models that were
further trained (fine-tuned) or weight-edited in-house for specific tasks.
All self-hosted models ran locally, with no data sent to third parties.

All scientific claims, methodological choices, analyses, interpretations and
conclusions remain the authors' own. Where applicable, LLM-generated material
must be reviewed and revised before inclusion, and references must be verified
against their DOI, arXiv ID or ISBN.

Local software setup: vLLM with Python/PyTorch, plus R and RStudio.

## Package responsibility

segmantR owns microscopy cell/nucleus segmentation, manual annotation and
correction, model training, review and QuPath exchange. `hyperannotatR`
(formerly annotatR) owns HSI annotation and evolves independently.

The offline cell drawing engine was adapted from annotatR under its MIT licence
(copyright 2026 Raban Heller). Its JavaScript and CSS are maintained here as
`sgcanvas`; no annotatR or hyperannotatR runtime dependency is needed.
`sg_canvas(image, mask)` displays cell boundaries and `sg_canvas_correct()`
converts local pixel polygons into staged mask corrections. The app exposes
rectangle, polygon, freehand, circle, edit and erase tools when htmlwidgets and
magick are installed. Existing image origin/plane metadata is retained.

## Histology ROI annotations

The `sg_roi_*` APIs represent vector annotations independently of integer
instance masks and without an HSI annotation package dependency:

```r
frame <- sg_roi_frame(c(100, 80), pixel_size = c(0.5, 0.8), pixel_unit = "um")
roi <- sg_roi_rect(10, 10, 30, 25, label = "tissue")
layer <- sg_roi_layer_add(sg_roi_layer("review"), roi)
project <- sg_roi_project(frame, layer)
mask <- sg_roi_mask(project, type = "labelled")
sg_roi_mask_stats(mask, pixel_size = frame$pixel_size)
# sg_roi_write_qupath(project, "review.geojson")
# imported <- sg_roi_read_qupath("review.geojson")
```

Frames declare image dimensions, calibration and optional pyramid levels; they
load no pixel data. Geometry, layer editing and masks preserve image coordinates
(top-left origin, x right, y down). Existing `sg_mask`/`sg_export_qupath` APIs
remain available for instance-mask workflows. The ROI transfer does not include
the HSI application or control service. See `system.file("roi-transfer",
"README.md", package = "segmantR")` for provenance and limitations.

## Branding

Editable R sources and regeneration instructions are in
[tools/branding](https://github.com/CTTIR/segmantR/tree/main/tools/branding).
