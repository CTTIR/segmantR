# Changelog

## segmantR (development version)

- Collect reviewed pairs with
  [`sg_hitl_add()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  or the optional training controls in
  [`sg_app()`](https://cttir.github.io/segmantR/reference/sg_app.md).
  Use
  [`sg_hitl_prepare()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md),
  [`sg_hitl_train()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  and
  [`sg_hitl_propose()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  to train StarDist and stage the next mask for review. Fixed subject
  assignments keep validation and test groups separate as the collection
  grows.
- Start with pretrained fluorescence proposals or fine-tune the same
  StarDist base. Replace an existing review with
  [`sg_hitl_replace()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  while retaining its subject, channel and split.
- Check the image binding before plotting or re-exporting tablet masks.
  Shiny protects unsaved candidates and checks uploaded returns before
  collection. A full dataset check now covers in-memory tiles as well.
- Keep large instance IDs distinct during StarDist training. Validate
  model files before prediction and stage training and archive writes to
  protect existing models if saving fails.
- [`sg_package_model()`](https://cttir.github.io/segmantR/reference/sg_package_model.md)
  now resolves relative archive paths before changing into the temporary
  directory.
- [`sg_export_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md)
  and
  [`sg_import_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md)
  exchange an image preview and exact instance labels with Masque on
  iPad. The Masque panel in
  [`sg_app()`](https://cttir.github.io/segmantR/reference/sg_app.md)
  supports the same workflow. Returns are staged for review. A tablet
  document created independently opens as a new image and mask. Masque
  files with names made up entirely of Unicode whitespace are now
  rejected both on import and before writing a file for the tablet.
- [`sg_extract_upper_mean()`](https://cttir.github.io/segmantR/reference/sg_extract_upper_mean.md)
  measures upper-tail intensities within each object, reporting ties,
  available support and sparse label IDs. It recognises content-bound
  masks and respects image and mask exclusions.
- [`sg_train_stardist()`](https://cttir.github.io/segmantR/reference/sg_train_stardist.md)
  requires a nonempty validation split by default. Training-only fits
  require explicit permission via `require_validation = FALSE`. The
  trainer checks the fitting tiles against their manifest, and leaves
  test payloads unopened. Optimised StarDist thresholds survive model
  packaging as numeric fields in the model card.
- Dataset preparation and mask scoring reject incompatible frames.
  Instance scores include detection counts and distinguish ties at IoU
  0.5 from strict panoptic matches in the `detection` attribute.
- [`sg_temporal_consistency()`](https://cttir.github.io/segmantR/reference/sg_temporal_consistency.md)
  compares foreground on shared spectral support and retains gaps,
  timing boundaries and empty pairs in the report. Threshold and
  watershed masks retain additional segmentation settings.
- [`sg_from_hsi_block()`](https://cttir.github.io/segmantR/reference/sg_from_hsi_block.md)
  verifies a supplied hypervideoR observation receipt before selecting
  channels or slots. Existing blocks without the field continue to use
  their existing checks.
- Spectral watershed segmentation now excludes unsupported samples
  during seed selection, flooding and expansion, including the membrane
  channel. Threshold and watershed proposals check an input digest
  before handoff. Recompute older spectral proposals to acquire this
  binding.
- Both guides now demonstrate support, revision checks and the limits of
  a single-frame result.
- The app displays mask overlays beside the correction canvas on wide
  screens. Review and export follow the inspection area on smaller
  screens. The measurements table scrolls within its panel.
- The quickstart and introductory guide show candidate review using a
  synthetic fluorescence image.

## segmantR 0.3.0

- The cell annotation canvas of the app works after a protocol run on an
  image without a declared `id`, such as the built-in examples. The run
  binds its mask to the content hash of the image, which
  [`sg_canvas()`](https://cttir.github.io/segmantR/reference/sg_canvas.md)
  did not accept as the same image, so the canvas showed “Canvas image
  and mask must have matching dimensions, identity, origin and plane”
  after every run.

- [`sg_plot_overlay()`](https://cttir.github.io/segmantR/reference/sg_plot_overlay.md)
  draws cell outlines along the pixel edges of each cell. It used to
  draw every boundary pixel as a hollow square, which looked like a grid
  on small images and covered the cells on large ones. `fill_alpha` now
  fills the whole cell region, as documented, instead of only the
  boundary pixels. A `channel` that does not exist and a `mask` whose
  size differs from the image are errors instead of a failed subscript
  or a misplaced overlay.

- [`sg_plot_mask()`](https://cttir.github.io/segmantR/reference/sg_plot_mask.md)
  accepts character, factor and logical feature columns, such as cluster
  names with `color_by = "cluster"`, and draws them with a discrete
  scale; they stopped with “Discrete value supplied to a continuous
  scale”. Features are matched to cells by `cell_id`. With
  `color_by = "id"` the background is no longer a legend entry and the
  legend is hidden for more than 20 cells, where it used to push the
  image off the plot.

- [`sg_plot_mask()`](https://cttir.github.io/segmantR/reference/sg_plot_mask.md)
  and
  [`sg_plot_comparison()`](https://cttir.github.io/segmantR/reference/sg_plot_comparison.md)
  start their colour scales above the darkest fifth of the viridis
  palette, which was nearly invisible on the dark grey background.
  [`sg_plot_features()`](https://cttir.github.io/segmantR/reference/sg_plot_features.md)
  uses a viridis scale for numeric, character, factor and logical
  `color` columns.
  [`sg_plot_comparison()`](https://cttir.github.io/segmantR/reference/sg_plot_comparison.md)
  reports identical panel titles clearly; its `image` argument is
  documented as not drawn. Both mask plots keep a small plot margin, so
  the legend is no longer clipped at the edge of the figure.

- [`plot()`](https://rdrr.io/r/graphics/plot.default.html) for ROIs
  draws in image orientation (y pointing down) with ‘ggplot2’ 4.0.0 or
  later; the y axis pointed up because `coord_sf()` ignores a reversed y
  scale. [`plot()`](https://rdrr.io/r/graphics/plot.default.html) for
  ROI masks gives every label its own colour when labels share a legend
  colour, which is the default for labels from different layers (they
  were all drawn in the same grey).

- [`sg_evaluate_segmentation()`](https://cttir.github.io/segmantR/reference/sg_evaluate_segmentation.md)
  counts the overlap of all instance pairs in one pass over the pixels.
  The values are unchanged; 400 cells in a 240 x 240 image took about
  two and a half minutes and now take a fraction of a second. The area
  filter of
  [`sg_segment_threshold()`](https://cttir.github.io/segmantR/reference/sg_segment_threshold.md),
  [`summary()`](https://rdrr.io/r/base/summary.html) for masks and the
  outline and centroid helpers of the plots no longer scan the image
  once per cell. [`summary()`](https://rdrr.io/r/base/summary.html) for
  masks returns its rows sorted by `cell_id`.

- [`new_sg_mask()`](https://cttir.github.io/segmantR/reference/new_sg_mask.md)
  rejects arrays with more than one plane; a 3D array became a wrong
  matrix. A single plane stored as an array (height x width x 1) is
  still accepted.
  [`sg_extract_features()`](https://cttir.github.io/segmantR/reference/sg_extract_features.md)
  reports channel numbers that are out of range.

- New “Get started” vignette
  ([`vignette("segmantR")`](https://cttir.github.io/segmantR/articles/segmantR.md))
  with a first segmentation, measurement and evaluation workflow, a
  package help topic
  ([`?segmantR`](https://cttir.github.io/segmantR/reference/segmantR-package.md)),
  and a grouped reference index on the website. The examples of the
  plotting functions use the built-in example image, and their help
  pages name the functions that exist
  ([`sg_extract_features()`](https://cttir.github.io/segmantR/reference/sg_extract_features.md),
  [`sg_evaluate_segmentation()`](https://cttir.github.io/segmantR/reference/sg_evaluate_segmentation.md)).

- Figures on the website keep their true colours in dark mode. The
  default dark-mode filter inverted them, so that fluorescence images
  looked like bright-field images and colour bars were reversed.

- Python setup selects `tensorflow` on macOS for both GPU preferences,
  avoiding the unavailable `tensorflow-cpu` macOS distribution. The
  preference selects a distribution; actual device support remains
  runtime dependent.

- [`sg_active_learning_loop()`](https://cttir.github.io/segmantR/reference/sg_active_learning_loop.md)
  documentation and messages now accurately describe annotation-task
  preparation. It does not apply corrections or train a model;
  `final_model` remains the supplied initial model.

- StarDist fine-tuning now saves a separate reloadable model under the
  requested output directory and applies the requested learning rate.
  Pretrained weights and architecture are copied without changing the
  download cache; existing model destinations are rejected. Python setup
  includes TensorBoard for StarDist training logs. Custom StarDist
  inference explicitly loads saved configuration and weights instead of
  creating a random model and overwriting configuration.

- Cellpose fine-tuning now uses the supported Cellpose 3 training API
  and returns the saved weights file. Training and inference share
  explicit channel selectors. Obsolete model aliases and missing custom
  weights fail before fallback model loading.

- Python setup now requests Cellpose 3.x for the legacy named models and
  rejects incompatible versions before model loading. Cellpose 4/SAM is
  not silently substituted; restart R after changing a loaded Python
  environment.

- Propagation provenance now records whether lambda was applied and the
  pure-R membrane threshold. Documentation distinguishes EBImage
  distance/gradient weighting from the fixed pure-R membrane barrier;
  progress messages count actual cells even when label identifiers are
  sparse.

- The EBImage propagation engine honours `expand_max` using the same
  four-neighbour support bound as the pure-R engine. It previously
  ignored the bound and could fill the entire image even when
  `expand_max = 0`. Label assignment inside that bound remains
  engine-specific. Propagation validates nonnegative integer bounds and
  matching image/mask dimensions, and records the bound in EBImage
  result metadata.

- Release metadata are consistent for the CRAN submission: the version
  is recorded in `DESCRIPTION`, `CITATION.cff` and `.zenodo.json`, and
  the citation in the README uses the package title and the current
  version (it still named 0.1.0).

- `citation("segmantR")` now returns a proper reference (new
  `inst/CITATION`), and the README marks the package as stable.

- Documentation was regenerated with roxygen2 8.1.1; the help pages are
  unchanged.

- The pkgdown site loads self-hosted Plausible analytics, and the README
  statement on the use of LLM tools mentions fine-tuned and
  weight-edited local models.

- The help pages and the README use British spelling throughout
  (greyscale, labelling, licence).

## segmantR 0.2.0

- segmantR no longer starts or installs Python by itself. Without a
  configured Python, recent ‘reticulate’ versions download one with
  ‘uv’, and the backend checks (for example
  `sg_protocol_list(check_available = TRUE)` or a StarDist run through
  [`sg_predict_model()`](https://cttir.github.io/segmantR/reference/sg_predict_model.md))
  triggered that. The Cellpose, StarDist and Mesmer backends now count
  as available only when Python is already running, when
  `RETICULATE_PYTHON` or `RETICULATE_PYTHON_ENV` names one, or with
  `options(segmantR.python = TRUE)`; see “Selecting Python” in
  [`?sg_setup_python`](https://cttir.github.io/segmantR/reference/sg_setup_python.md).

- [`sg_segment_threshold()`](https://cttir.github.io/segmantR/reference/sg_segment_threshold.md)
  treats `NA` pixels, such as nodata values, as background. An `NA`
  inside an object used to stop the morphological opening with an error,
  and with `method = "adaptive"` it blanked the part of the image below
  and to the right of it.

- The TIFF reader behind
  [`sg_import_interchange()`](https://cttir.github.io/segmantR/reference/sg_import_interchange.md)
  and dataset and training masks reads compressed single-sample uint32
  values from 2^31 as unsigned (they came back negative or `NA`),
  compressed float images (which failed) and compressed palette images
  as their colour indices (as uncompressed ones already were) instead of
  colour map values. Planar-separate multi-sample images, which came
  back with wrong values, and images with fewer than 8 bits per sample
  or compressed 64-bit samples now signal a `DTYPE_MISMATCH` error.

- On R \< 4.5, SHA-256 digests from the ‘openssl’ fallback are plain
  strings like those of
  [`tools::sha256sum()`](https://rdrr.io/r/tools/sha256sum.html) instead
  of carrying the class `"hash"`, and
  [`tools::sha256sum()`](https://rdrr.io/r/tools/sha256sum.html) is
  looked up at run time, so checks on older R no longer report it as a
  missing object.

- [`sg_roi_write_qupath()`](https://cttir.github.io/segmantR/reference/sg_roi_write_qupath.md)
  records the level of the written coordinates as `annotatr_level` in
  the feature metadata, as
  [`sg_roi_write_geojson()`](https://cttir.github.io/segmantR/reference/sg_roi_write_geojson.md)
  does in its `level` property; it used to record the ROI’s own level.

- A layer style with named colours keeps the colours of labels that are
  not in the layer yet; adding another label first used to drop them, so
  those labels later received palette colours.

- The Macenko stain estimate of
  [`sg_stain_deconvolve()`](https://cttir.github.io/segmantR/reference/sg_stain_deconvolve.md)
  (the default `method`) points the principal axes into the positive
  optical density octant before it measures stain angles. With the
  arbitrary sign of the axes, the stain vectors were wrong for about
  half of simulated H&E images and haematoxylin and eosin were mixed;
  results change for those images.

- [`sg_create_annotation_task()`](https://cttir.github.io/segmantR/reference/sg_create_annotation_task.md)
  with both `region` and `initial_mask` crops the mask to the region
  before scoring patches; the region-relative patches used to be scored
  on the wrong part of the mask.

- Compressed (for example LZW) multi-sample TIFFs such as RGB images are
  read with the integer values of their declared dtype, as uncompressed
  ones are; they came back scaled to \[0, 1\]. This affects
  [`sg_import_interchange()`](https://cttir.github.io/segmantR/reference/sg_import_interchange.md)
  and dataset and training masks stored as TIFF.

- Every exported function has an example. The examples run except where
  they need Python
  ([`sg_setup_python()`](https://cttir.github.io/segmantR/reference/sg_setup_python.md),
  [`sg_train_cellpose()`](https://cttir.github.io/segmantR/reference/sg_train_cellpose.md),
  [`sg_active_learning_loop()`](https://cttir.github.io/segmantR/reference/sg_active_learning_loop.md)
  and the Cellpose, StarDist and Mesmer segmentation calls, which stay
  in `\dontrun{}`); Shiny launches run only in interactive sessions. The
  help topics `example_images` and `example_masks`, which described data
  objects that do not exist, are folded into
  [`?sg_example_image`](https://cttir.github.io/segmantR/reference/sg_example_image.md).
  [`sgCanvasOutput()`](https://cttir.github.io/segmantR/reference/sgCanvasOutput.md)
  and
  [`renderSgCanvas()`](https://cttir.github.io/segmantR/reference/sgCanvasOutput.md)
  explain a missing ‘htmlwidgets’. Unused packages are dropped from
  Suggests.

- The README and `CITATION.cff` no longer cite the Zenodo DOI, which is
  not registered yet; it will be added once the Zenodo record is
  published.

- [`sg_run_app()`](https://cttir.github.io/segmantR/reference/sg_run_app.md)
  restores the previous value of the option `segmantR.app_env` when the
  app stops.

- [`sg_example_image()`](https://cttir.github.io/segmantR/reference/sg_example_image.md)
  and
  [`sg_example_mask()`](https://cttir.github.io/segmantR/reference/sg_example_mask.md)
  no longer reset the caller’s random number stream; the example data
  are unchanged.

- PNG export in
  [`sg_export_mask()`](https://cttir.github.io/segmantR/reference/sg_export_mask.md)
  closes its graphics device when drawing fails.

- [`sg_setup_python()`](https://cttir.github.io/segmantR/reference/sg_setup_python.md)
  installs `cellpose` rather than the `cellpose[gui]` desktop extra when
  `gpu = TRUE`, installs into the environment type it created, and names
  `use_condaenv()` after creating a conda environment.

- A layer created without labels keeps the colour of its style, so the
  first ROI label added with
  [`sg_roi_layer_add()`](https://cttir.github.io/segmantR/reference/sg_roi_layer_add.md)
  receives it instead of a palette colour.

- ROI constructors match the reserved `...` names `author`, `source` and
  `id` exactly; attributes such as `idx` or `source_file` no longer
  overwrite them by partial matching.

- [`sg_roi_intersect()`](https://cttir.github.io/segmantR/reference/sg_roi_setops.md)
  and
  [`sg_roi_difference()`](https://cttir.github.io/segmantR/reference/sg_roi_setops.md)
  return an ROI with an empty polygon when the result is empty. They
  used to warn about a repaired geometry and return an ROI without
  geometry that broke
  [`sg_roi_area()`](https://cttir.github.io/segmantR/reference/sg_roi_area.md),
  [`sg_roi_centroid()`](https://cttir.github.io/segmantR/reference/sg_roi_centroid.md)
  and layer summaries.

- [`sg_read_envi()`](https://cttir.github.io/segmantR/reference/sg_read_envi.md)
  keeps a matrix when one band is read from a one-row or one-column
  window; it used to drop to a vector and fail.

- uint32 TIFF planes and 4-byte ENVI integers decode the value 2^31 (and
  ENVI int32 -2^31) exactly instead of as `NA`. 8- and 16-bit reading is
  unchanged.

- [`sg_create_annotation_task()`](https://cttir.github.io/segmantR/reference/sg_create_annotation_task.md)
  records the image’s `id` as `image_id` instead of `NA`.

- [`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md)
  rounds tile offsets back to pixel indices instead of truncating them,
  so tiles of images with a fractional `downsample` are no longer cut
  one pixel too high or too far left.

- Grouped dataset splits
  ([`sg_dataset_manifest()`](https://cttir.github.io/segmantR/reference/sg_dataset_manifest.md),
  [`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md))
  no longer leave a requested split empty when there are enough groups
  to fill every split, for example three subjects with
  `split = c(train = 0.8, validation = 0.1, test = 0.1)`.

- [`sg_roi_write_geojson()`](https://cttir.github.io/segmantR/reference/sg_roi_write_geojson.md)
  records the level of the written coordinates in each feature’s `level`
  property. It used to record the ROI’s own level, so
  [`sg_roi_read_geojson()`](https://cttir.github.io/segmantR/reference/sg_roi_read_geojson.md)
  rescaled ROIs drawn at a level other than the export level.

- [`sg_import_interchange()`](https://cttir.github.io/segmantR/reference/sg_import_interchange.md)
  accepts bundles whose integer image was exported with `image_tiff`;
  the float64 TIFF planes are restored to integer storage before the
  content digest is checked.

- [`sg_roi_mask()`](https://cttir.github.io/segmantR/reference/sg_roi_mask.md)
  no longer rasterises right triangles (and other polygons with two
  distinct x and y values) as their bounding rectangle; the rectangle
  fast path now requires four corners and axis-aligned edges.

- The morphological opening in
  [`sg_segment_threshold()`](https://cttir.github.io/segmantR/reference/sg_segment_threshold.md)
  (default `open = 5`) clips its erosion and dilation windows at the
  image edge. Objects touching the border keep their full extent instead
  of losing a band of `open %/% 2` pixels, border objects at least
  `open %/% 2 + 1` pixels thick survive the opening, and images smaller
  than `open` in a dimension (for example 3 x 10 pixels) no longer fail.

- Bilinear upsampling in
  [`sg_preprocess()`](https://cttir.github.io/segmantR/reference/sg_preprocess.md)
  no longer extrapolates at the top and left edges, where it could
  produce values outside the input range (for example negative
  intensities).

- The `"ruifrok"` stain matrix of
  [`sg_stain_deconvolve()`](https://cttir.github.io/segmantR/reference/sg_stain_deconvolve.md)
  (also the Macenko fallback) now holds the haematoxylin and eosin
  vectors; its second vector was the DAB vector, so the `eosin` channel
  measured DAB.

- [`sg_stain_deconvolve()`](https://cttir.github.io/segmantR/reference/sg_stain_deconvolve.md)
  reads stain matrices column-wise, as documented, for the built-in
  Ruifrok vectors, Macenko estimates and user matrices alike; it used to
  mix rows and columns and returned wrong concentrations. Macenko
  estimates put haematoxylin first.

- Morphology features no longer fail on single-pixel cells (shape
  descriptors are `NA` there), which also fixes
  [`sg_filter_cells()`](https://cttir.github.io/segmantR/reference/sg_filter_cells.md)
  and CSV export of such masks. Line-shaped cells get eccentricity 1
  instead of `NA`, so `max_eccentricity` removes them. Solidity uses the
  convex hull of the pixel squares and circularity is capped at 1; both
  could exceed 1 before.

- [`sg_evaluate_segmentation()`](https://cttir.github.io/segmantR/reference/sg_evaluate_segmentation.md)
  reports `ap50` and `ap75` as the instance-segmentation average
  precision TP / (TP + FP + FN) used by Cellpose and StarDist; they
  previously repeated the F1 score.

- [`sg_segment_watershed()`](https://cttir.github.io/segmantR/reference/sg_segment_watershed.md)
  computes the distance transform inside the foreground and floods only
  foreground pixels, level by level along the surface. Previously every
  image came back as one object covering the whole plane, and
  `membrane_channel` had no effect; results change.

- The watershed fix above and the morphological opening fixes change the
  masks of the bundled protocols `watershed.distance.v1`,
  `watershed.h_minima.v1`, `threshold.otsu.v1`, `threshold.triangle.v1`
  and `threshold.adaptive.v1`, although their ids, versions and protocol
  digests are unchanged. Run records tell the results apart by
  `runtime$segmantR_version`.

- Standardize the named v5 package logo across README, documentation
  pages and available application headers, with matching light and dark
  artwork.

- [`sg_image_channels()`](https://cttir.github.io/segmantR/reference/sg_image_channels.md),
  [`sg_read_window()`](https://cttir.github.io/segmantR/reference/sg_read_window.md),
  [`sg_read_field()`](https://cttir.github.io/segmantR/reference/sg_read_field.md)
  and
  [`sg_read_fields()`](https://cttir.github.io/segmantR/reference/sg_read_fields.md)
  read rectangular pixel windows of single channels from multi-channel
  TIFF/QPTIFF images through GDAL;
  [`sg_display_range()`](https://cttir.github.io/segmantR/reference/sg_display_range.md),
  [`sg_slide_display_ranges()`](https://cttir.github.io/segmantR/reference/sg_slide_display_ranges.md)
  and
  [`sg_display_levels()`](https://cttir.github.io/segmantR/reference/sg_display_levels.md)
  derive display ranges from slide samples and from the signal of
  called-positive cells. imager moves to Suggests.

- Adds independent `sg_roi_*` histology annotation objects, layers,
  project provenance, geometry operations, GeoJSON/QuPath exchange and
  integer ROI masks. A metadata-only frame records explicit pyramid
  dimensions and pixel calibration. These APIs do not require
  hyperannotatR (formerly annotatR) or an HSI backend. Existing
  instance-mask APIs remain unchanged. QuPath UUID derivation and legacy
  metadata keys are retained.

- Direct QuPath ROI exports retain imported measurements, metadata,
  image planes and nucleus geometry. ROI mask statistics reject invalid
  physical calibration.

- Added an independent cell annotation canvas adapted from annotatR,
  with rectangle, polygon, freehand, circle, edit and erase tools.
  Corrections preserve image binding, reject overlaps and stale
  revisions, and enter the existing staged review workflow. No
  hyperannotatR dependency is required.

- The
  [`sg_interchange_capabilities()`](https://cttir.github.io/segmantR/reference/sg_interchange_capabilities.md)
  profile `partner_annotatR` is renamed `partner_hyperannotatR` for the
  planned HSI partner contract; its status remains `planned`.

- Physical areas use current array pixel calibration once after
  resampling. Level-0 geometry and OME spacing are unchanged; corrected
  downsampled measurement assets have new digests and require explicit
  revalidation. Resampling rejects nonfinite targets and unsupported
  anisotropic pixels before interpolation.

- PNG mask previews allocate colours for present labels, including
  sparse IDs. Label cleanup avoids unnecessary integer overflow and
  rejects splits that would exhaust the supported label range before
  changing labels.

- Generate canonical numeric digits from the exact binary64 value and
  apply explicit ties-to-even rounding, avoiding platform-dependent
  printf behaviour. Exact binary inputs cover Windows halfway cases and
  display-separator changes.

- Canonical JSON numbers now use the shortest round-tripping decimal for
  large integer-valued doubles, use JSON parsing consistently across
  platforms, and ignore the display decimal separator. Corrected text
  changes digests for affected values; re-export affected manifests as
  new versions rather than rewriting historical checksums. Existing
  authenticated fixtures are unchanged.

- Count and process only present mask labels without phantom feature or
  export rows. Filtering still renumbers retained objects and now maps
  border flags to those output labels. Reject non-finite, fractional,
  negative and out-of-range labels before integer conversion; full
  uint32 IDs above 2147483647 remain unsupported.

- Preserve the exact bytes of authenticated synthetic QuPath fixtures
  during Git checkout, including when automatic CRLF conversion is
  enabled. Existing fixture contents and integrity digests are
  unchanged.

All additions are backward compatible: existing functions keep their
signatures and defaults, and objects created by segmantR 0.1.0 remain
valid. See `system.file("interop", "INTEROP.md", package = "segmantR")`
for the contracts, migration notes and security boundaries.

### Interchange (`segmantR-interchange-v1`)

- Public JSON Schema family under `inst/schema/segmantR-interchange-v1/`
  (manifest, image, mask, legend, integrity, GeoJSON profile, run,
  runtime, protocol, capabilities, dataset manifest, model card, QuPath
  `run.json`, StarDist model manifest).
- [`sg_interchange_capabilities()`](https://cttir.github.io/segmantR/reference/sg_interchange_capabilities.md),
  [`sg_interchange_manifest()`](https://cttir.github.io/segmantR/reference/sg_interchange_manifest.md),
  [`sg_export_interchange()`](https://cttir.github.io/segmantR/reference/sg_export_interchange.md),
  [`sg_import_interchange()`](https://cttir.github.io/segmantR/reference/sg_import_interchange.md),
  [`sg_validate_interchange()`](https://cttir.github.io/segmantR/reference/sg_validate_interchange.md)
  and
  [`sg_hash_assets()`](https://cttir.github.io/segmantR/reference/sg_hash_assets.md):
  bundles with exact integer label TIFF, pixel-edge GeoJSON with stable
  object ids, legend, canonical long-format measurements (CSV, optional
  Parquet), optional OME-TIFF image and RDS, and a SHA-256
  `integrity.json` inventory whose digest follows the qupflowR bundle
  rule.
- `sg_image` gains optional `id`, `plane`, `origin`, `bands`,
  `value_semantics`, `source_digest`, `transform_digest`, `provenance`;
  `sg_mask` gains `mask_type`, `legend`, `plane`, `origin`, review
  state, `provenance`, `id`.
- Staged/reviewed workflow with content revisions:
  [`sg_mask_legend()`](https://cttir.github.io/segmantR/reference/sg_mask_legend.md),
  [`sg_mask_revision()`](https://cttir.github.io/segmantR/reference/sg_mask_revision.md),
  [`sg_mask_status()`](https://cttir.github.io/segmantR/reference/sg_mask_status.md),
  [`sg_stage_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md),
  [`sg_review_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md),
  [`sg_replace_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md).
  Imports and predictions are staged; reviewed masks are only replaced
  with the expected revision and `overwrite = TRUE`.

### Declarative protocols (`segmantR-protocol-v1`)

- Registry in `inst/protocols/`: `threshold.otsu.v1`,
  `threshold.adaptive.v1`, `threshold.triangle.v1`,
  `watershed.distance.v1`, `watershed.h_minima.v1`,
  `propagate.voronoi.v1`, `postprocess.label-cleanup.v1`, and the
  optional `stardist.2d.v1`, `cellpose.2d.v1`, `mesmer.2d.v1`.
- [`sg_protocol_list()`](https://cttir.github.io/segmantR/reference/sg_protocol_list.md),
  [`sg_protocol_schema()`](https://cttir.github.io/segmantR/reference/sg_protocol_schema.md),
  [`sg_protocol_get()`](https://cttir.github.io/segmantR/reference/sg_protocol_get.md),
  [`sg_protocol_validate()`](https://cttir.github.io/segmantR/reference/sg_protocol_validate.md),
  [`sg_protocol_run()`](https://cttir.github.io/segmantR/reference/sg_protocol_run.md)
  with schema-valid run envelopes that record the exact delegate call;
  [`sg_cleanup_labels()`](https://cttir.github.io/segmantR/reference/sg_cleanup_labels.md).
- [`sg_select_channel()`](https://cttir.github.io/segmantR/reference/sg_select_channel.md)
  with registered band operations,
  [`sg_read_envi()`](https://cttir.github.io/segmantR/reference/sg_read_envi.md)
  and
  [`sg_envi_info()`](https://cttir.github.io/segmantR/reference/sg_envi_info.md)
  for windowed ENVI reads with explicit value semantics.

### Training, models and prediction

- [`sg_dataset_manifest()`](https://cttir.github.io/segmantR/reference/sg_dataset_manifest.md),
  [`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md)
  and
  [`sg_validate_training_manifest()`](https://cttir.github.io/segmantR/reference/sg_validate_training_manifest.md)
  with grouped, leakage-free splits.
- [`sg_train_stardist()`](https://cttir.github.io/segmantR/reference/sg_train_stardist.md)
  (optional Python runtime, checked after all data checks) and the
  backend-agnostic
  [`sg_predict_model()`](https://cttir.github.io/segmantR/reference/sg_predict_model.md).
- [`sg_package_model()`](https://cttir.github.io/segmantR/reference/sg_package_model.md)
  now writes a versioned `model_card.json`, `runtime.json`,
  `dataset_manifest.json`, `license.json` and `checksums.sha256` with
  relative paths (weights keep their directory structure or are
  referenced by hash);
  [`sg_load_model()`](https://cttir.github.io/segmantR/reference/sg_load_model.md)
  checks entry names, checksums, card version and backend. Archives from
  0.1.0 still load (reported as unverified).

### QuPath and StarDist

- [`sg_export_qupath()`](https://cttir.github.io/segmantR/reference/sg_export_qupath.md)/[`sg_import_qupath()`](https://cttir.github.io/segmantR/reference/sg_import_qupath.md)
  and readable Groovy templates (`inst/qupath/`) for interactive and
  `QuPath script` runs driven by `run.json`;
  [`sg_stardist_capabilities()`](https://cttir.github.io/segmantR/reference/sg_stardist_capabilities.md),
  [`sg_stardist_manifest()`](https://cttir.github.io/segmantR/reference/sg_stardist_manifest.md),
  [`sg_stardist_parameter_map()`](https://cttir.github.io/segmantR/reference/sg_stardist_parameter_map.md).
  Exercised with QuPath 0.7.0 and qupath-extension-stardist 0.6.0 in an
  opt-in test lane.

### Shiny

- [`sg_app()`](https://cttir.github.io/segmantR/reference/sg_app.md)
  builds the app from package code (protocol form from the registry,
  staged review with explicit overwrite, bundle export);
  [`sg_run_app()`](https://cttir.github.io/segmantR/reference/sg_run_app.md)
  launches it.
  [`sg_control_capabilities()`](https://cttir.github.io/segmantR/reference/sg_control_capabilities.md)
  reports the planned control service.

### Changes in behaviour

- Attaching the package no longer initialises Python to list backends;
  optional backends are checked when used.
- [`sg_segment_propagate()`](https://cttir.github.io/segmantR/reference/sg_segment_propagate.md)
  gains `engine`; the default `"auto"` keeps the previous behaviour.
- [`sg_apply_corrections()`](https://cttir.github.io/segmantR/reference/sg_apply_corrections.md)
  and
  [`sg_filter_cells()`](https://cttir.github.io/segmantR/reference/sg_filter_cells.md)
  keep the image binding, legend and review history of the input mask.

### Bug fixes

- `sg_segment_threshold(method = "adaptive")` no longer errors with
  “replacement has length zero”. The internal integral-image lookup now
  treats out-of-range indices as contributing zero, so adaptive
  thresholding works for all images.
- [`sg_read_image()`](https://cttir.github.io/segmantR/reference/sg_read_image.md)
  returned transposed arrays for images read through imager or EBImage
  (both store `[x, y]`); arrays are now `[y, x, channel]`.
- [`sg_preprocess()`](https://cttir.github.io/segmantR/reference/sg_preprocess.md)
  now keeps the history it documents.
- [`sg_segment_cellpose()`](https://cttir.github.io/segmantR/reference/sg_segment_cellpose.md)
  works with Cellpose 3.x, whose
  [`eval()`](https://rdrr.io/r/base/eval.html) no longer accepts `tile`.

## segmantR 0.1.0

- Initial release.
- Classical segmentation: adaptive thresholding, watershed, Voronoi
  propagation.
- Deep learning wrappers: Cellpose, StarDist, Mesmer (via reticulate).
- Human-in-the-loop annotation and correction workflow.
- Custom model training and portable model export (`.segmantR`
  archives).
- Feature extraction: intensity, morphology, texture, location.
- Shiny application with six tabs for interactive segmentation
  workflows.
- Export to GeoJSON, QuPath, CSV, SpatialExperiment.
- Bundled synthetic sample data for demonstrations.
