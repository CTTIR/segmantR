# Standard protocols, DNN training and QuPath/StarDist exchange

![segmantR logo](figures/logo.svg)![segmantR
logo](figures/logo-dark.svg)

The Zenodo DOI `10.5281/zenodo.21889962` is reserved for `segmantR` and
will resolve after publication.

**CTTIR · Hyperspectral imaging** ·
[segmantR](https://github.com/CTTIR/segmantR) ·
[Suite](https://github.com/CTTIR/hyperloom)

``` r

library(segmantR)
#> segmantR v0.3.0 -- Cell Segmentation with Human-in-the-Loop
#> Optional backends are checked when used; see sg_interchange_capabilities().
```

Reproducibility and data exchange in segmantR are illustrated using
versioned segmentation protocols, the neutral interchange format,
training datasets and model bundles, and the QuPath/StarDist adapter.
Everything executed here runs in R alone; steps that need Python or
QuPath are shown but not run.

## 1. Standard protocols

Protocols are declarative JSON definitions with whitelisted parameters.

``` r

protocols <- sg_protocol_list()
protocols[, c("id", "version", "status", "backend")]
#> # A tibble: 10 × 4
#>    id                           version status   backend        
#>    <chr>                        <chr>   <chr>    <chr>          
#>  1 cellpose.2d.v1               1.0.0   optional python-cellpose
#>  2 mesmer.2d.v1                 1.0.0   optional python-deepcell
#>  3 postprocess.label-cleanup.v1 1.0.0   core     segmantR-core  
#>  4 propagate.voronoi.v1         1.0.0   core     segmantR-core  
#>  5 stardist.2d.v1               1.0.0   optional python-stardist
#>  6 threshold.adaptive.v1        1.0.0   core     segmantR-core  
#>  7 threshold.otsu.v1            1.0.0   core     segmantR-core  
#>  8 threshold.triangle.v1        1.0.0   core     segmantR-core  
#>  9 watershed.distance.v1        1.0.0   core     segmantR-core  
#> 10 watershed.h_minima.v1        1.0.0   core     segmantR-core
```

Each parameter has a type, bounds, unit and calibration requirement:

``` r

spec <- sg_protocol_schema("threshold.otsu.v1")
spec[!spec$name %in% c("band_a_nm", "band_b_nm", "band_min_nm",
                       "band_max_nm"),
     c("name", "type", "unit", "maps_to")]
#> # A tibble: 9 × 4
#>   name                    type    unit  maps_to              
#>   <chr>                   <chr>   <chr> <chr>                
#> 1 band_operation          string  none  <channel selection>  
#> 2 channel                 integer index <channel selection>  
#> 3 channel_name            string  name  <channel selection>  
#> 4 fill_holes              boolean none  morphology.fill_holes
#> 5 max_area                integer px2   max_area             
#> 6 min_area                integer px2   min_area             
#> 7 open_size               integer px    morphology.open      
#> 8 wavelength_nm           number  nm    <channel selection>  
#> 9 wavelength_tolerance_nm number  nm    <channel selection>
```

Running a protocol delegates to the direct function with a recorded
argument mapping. The run envelope makes declarative and direct runs
comparable:

``` r

img <- sg_example_image("fluorescence_nuclei")
run <- sg_protocol_run(img, "threshold.otsu.v1", min_area = 5L,
                       output = "run")
#> ℹ Threshold applied using "otsu" method.
#> ✔ Segmented 8 objects via threshold (otsu).
run
#> <sg_run> "threshold.otsu.v1" 1.0.0: succeeded
#> Objects: 8 (instance, draft)
#> Revision:
#> sha256:fc0b0829ae7ff1d61736ab125bcdcaff87900097cbd417fcdd48c60b2fe9a0d1
str(run$record$delegate$arguments)
#> List of 6
#>  $ channel   : int 1
#>  $ image     : chr "<input:image>"
#>  $ max_area  : int 5000
#>  $ method    : chr "otsu"
#>  $ min_area  : int 5
#>  $ morphology:List of 2
#>   ..$ fill_holes: logi TRUE
#>   ..$ open      : int 5
direct <- sg_segment_threshold(img, method = "otsu", min_area = 5L)
#> ℹ Threshold applied using "otsu" method.
#> ✔ Segmented 8 objects via threshold (otsu).
identical(direct$labels, run$mask$labels)
#> [1] TRUE
```

Invalid input is refused with classified conditions instead of being
guessed:

``` r

res <- sg_protocol_validate("threshold.otsu.v1", img, min_area = -1L,
                            error = FALSE)
res$error$code
#> [1] "PARAMETER_OUT_OF_RANGE"
try(sg_protocol_run(img, "mesmer.2d.v1"))
#> Error in .sg_check_inputs(p, inputs, params) : 
#>   "mesmer.2d.v1" needs at least 2 channels; the image has 1.
```

Post-processing is a protocol too:

``` r

clean <- sg_protocol_run(run$mask, "postprocess.label-cleanup.v1",
                         min_area = 40L, fill_holes = TRUE)
clean$n_cells
#> [1] 8
```

### Hyperspectral channels

Bands are selected by index, name, wavelength or a registered operation;
value semantics are declared, never inferred.

``` r

set.seed(124)
cube <- array(runif(32 * 32 * 3), dim = c(32, 32, 3))
hsi <- new_sg_image(cube, channels = c("b460", "b550", "b650"),
                    bands = data.frame(wavelength_nm = c(460, 550, 650)),
                    value_semantics = "reflectance")
nd <- sg_select_channel(hsi, band_operation = "normalized_difference",
                        band_a_nm = 650, band_b_nm = 550)
nd$provenance$band_selection[c("operation", "wavelength_nm")]
#> $operation
#> [1] "normalized_difference"
#> 
#> $wavelength_nm
#> [1] 650 550
```

### Carry a spectral crop through a video gap

A single TIVITA acquisition and a Cubert recording can both supply a
bounded block via
[`hv_read_block()`](https://cttir.github.io/hypervideoR/reference/hv_open.html).
Use
[`sg_from_hsi_block()`](https://cttir.github.io/segmantR/reference/sg_from_hsi_block.md)
on the checked result. With a recorded observation digest, the complete
block is verified by hypervideoR before extracting a slot. Keep that
package current. This exercise builds a small synthetic block in the
same row, column, band, slot order. Its two stored planes correspond to
original slots 8 and 14. They have no measured time interval or
calibrated wavelength axis.

``` r

check_hsi <- function(...) {
  if (!all(...)) {
    cli::cli_abort("The spectral handoff changed.", class = "hsi_example_error")
  }
}
d <- c(36L, 54L, 2L, 2L)
signal <- array(0, d)
x <- col(signal[, , 1, 1])
y <- row(signal[, , 1, 1])
spot <- function(cx, cy) exp(-((x - cx)^2 + (y - cy)^2) / 42)
signal[, , 1, 1] <- spot(12, 14)
signal[, , 1, 2] <- spot(16, 15) + spot(40, 23)
signal[, , 2, 2] <- 1 - signal[, , 1, 2]
valid <- array(TRUE, d)
valid[, 26:28, 2, 2] <- NA
valid[10:12, 14:17, 1, 2] <- FALSE
block <- list(
  values = signal, valid = valid,
  spatial = array(TRUE, d[c(1, 2, 4)]), band_valid = matrix(TRUE, 2, 2),
  frames = data.frame(frame_id = c("scene-8", "scene-14"), slot = c(8L, 14L)),
  bands = data.frame(native_index = c(12L, 34L), wavelength = NA_real_),
  geometry = list(origin = c(30, 50), transform = diag(3)),
  quantity = list(domain = "unknown", unit = "native", applied = FALSE),
  provenance = list(source_sha256 = digest::digest(signal, algo = "sha256"),
                    product = "synthetic", interpretation = "demo-grid")
)
frame <- sg_from_hsi_block(block, slot_id = 14)
check_hsi(frame$plane$t == 13L, identical(frame$pixels, signal[, , , 2]))
```

The membrane surface uses the second band. Its unknown stripe must block
both flooding and expansion. The small exclusion in the first band
remains unavailable as well. A label of zero on either region does not
establish known background.

``` r

candidate_hsi <- sg_segment_watershed(
  frame, channel = 1L, membrane_channel = 2L, seed_method = "distance",
  h = 0.3, expand_pixels = 2L
)
#> ℹ Generated 2 seeds via "distance".
#> ✔ Watershed segmented 2 objects.
proposal <- sg_instance_proposals(candidate_hsi, frame, slot = 14L)
check_hsi(
  proposal$status == "staged",
  sum(is.na(proposal$support)) == 108L,
  sum(!proposal$support, na.rm = TRUE) == 12L,
  all(proposal$labels[!proposal$valid] == 0L)
)
proposal$instances
#>   local_id clipped confidence
#> 1        1   FALSE         NA
#> 2        2   FALSE         NA
```

``` r

local({
  old <- par(mfrow = c(1, 2), mar = c(0, 0.3, 2, 0.3), bg = "white")
  on.exit(par(old))
  draw <- function(a, colours, title) {
    image(t(a[nrow(a):1, ]), col = colours, axes = FALSE,
          asp = (nrow(a) - 1) / (ncol(a) - 1), main = title,
          col.main = "#173451", cex.main = 0.95)
  }
  draw(frame$pixels[, , 1], hcl.colors(128, "Viridis"), "Slot 14, band 12")
  state <- 1L * (proposal$labels > 0L)
  state[!proposal$valid] <- 2L
  state[is.na(proposal$support)] <- 3L
  draw(state, c("#edf6fc", "#1565c0", "#ee9a36", "#9aa9b8"),
       "Candidate and support")
})
```

![Two synthetic spots appear beside a map of staged objects with an
orange excluded patch and a grey unknown
stripe.](protocols-and-interop_files/figure-html/inspect-support-1.png)

Blue marks supported objects. Orange marks exclusions and grey marks
unknown support.

### Test a rejected handoff

The same local instance number can recur in other recordings. Keep the
source, original slot and transform with the proposal. Changing even one
of those inputs means the candidate needs a new check.

``` r

different <- block
different$provenance$source_sha256 <- strrep("f", 64)
other <- sg_from_hsi_block(different, slot_id = 14)
refused <- function(expr) inherits(tryCatch(expr, error = identity), "error")
check_hsi(
  refused(sg_instance_proposals(candidate_hsi, other)),
  refused(sg_instance_proposals(candidate_hsi, frame, slot = 8L)),
  refused(sg_from_hsi_block(block, slot_id = 9L))
)
```

A staged object is a candidate for this frame only. Establish tracking,
registration and reviewer approval separately. Keep the original frame
flags and support alongside it. Existing masks without the new input
digest need fresh segmentation before a spectral handoff.

Optional DNN protocols check their backend when they run and never fall
back to another method:

``` r

dnn <- sg_protocol_run(img, "stardist.2d.v1", output = "run")
dnn$record$status
#> [1] "unavailable"
```

## 2. Neutral interchange

A bundle contains an integer label TIFF, exact pixel-edge GeoJSON with
stable object ids, the legend, long-format measurements, a manifest and
a SHA-256 inventory.

``` r

dest <- file.path(tempdir(), "segmantR-bundle")
unlink(dest, recursive = TRUE)
bundle <- sg_export_interchange(run, dest, image = img)
list.files(dest)
#> [1] "integrity.json"   "manifest.json"    "mask.legend.json" "mask.tif"        
#> [5] "measurements.csv" "objects.geojson"
bundle$bundle_digest
#> [1] "sha256:2c4da75cf7cafb21da4d549063beb7300ee0aef34c0e8ac1db26002609b2bfdf"
```

On import, integrity, schema, dtype, orientation, plane, legend and
agreement between GeoJSON and TIFF are verified. The resulting mask is
returned as a **staged** mask:

``` r

imported <- sg_import_interchange(dest,
                                  expected_digest = bundle$bundle_digest)
imported$checks[, c("check", "status")]
#> # A tibble: 15 × 2
#>    check               status
#>    <chr>               <chr> 
#>  1 format              ok    
#>  2 integrity           ok    
#>  3 expected_digest     ok    
#>  4 manifest            ok    
#>  5 assets              ok    
#>  6 plane               ok    
#>  7 legend_sidecar      ok    
#>  8 mask_tiff           ok    
#>  9 mask_content_digest ok    
#> 10 geojson_features    ok    
#> 11 geojson_vs_tiff     ok    
#> 12 legend              ok    
#> 13 mask_contract       ok    
#> 14 mask_revision       ok    
#> 15 measurements        ok
sg_mask_status(imported$mask)$status
#> [1] "staged"
```

Reviewed masks are protected:

``` r

reviewed <- sg_review_mask(imported$mask,
                           expected_revision = sg_mask_revision(imported$mask))
candidate <- clean
try(sg_replace_mask(reviewed, candidate))
#> <sg_mask>: 64 x 64, 8 cells
#> Status: reviewed
replaced <- sg_replace_mask(reviewed, candidate,
                            expected_revision = sg_mask_revision(reviewed),
                            overwrite = TRUE)
sg_mask_status(replaced)$status
#> [1] "reviewed"
```

### Edit an instance mask in Masque

For pencil edits on iPad, export a full-resolution preview with the
original labels. Use one channel for greyscale or supply three indices
in RGB order. Omit `mask` to start with a blank layer. The file is
unencrypted, so choose a non-identifying display name and an appropriate
transfer route.

The example checks an unedited return. After editing on the tablet, pass
the saved file as the first argument of
[`sg_import_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md).
Keep the same source objects, including their review history, for that
call.

``` r

if (requireNamespace("png", quietly = TRUE) &&
    requireNamespace("zip", quietly = TRUE) &&
    utils::packageVersion("zip") >= "3.0.0") {
  path <- tempfile(fileext = ".masque")
  sg_export_masque(img, run$mask, path, name = "Nuclei", channels = 1L)
  result <- sg_import_masque(path, img, run$mask)
  stopifnot(identical(result$mask$labels, run$mask$labels),
            identical(sg_mask_status(result$mask)$status, "staged"))
  sg_plot_overlay(result$image, result$mask)
  unlink(path)
}
```

The returned mask is a candidate, even when `result$reviewed_on_device`
is true. If a draft includes an earlier review, inspect
`result$snapshot` separately. Check the boundaries and the classes of
new objects before accepting the candidate. Recompute measurements on
the original image.

For a file created independently on iPad, call `sg_import_masque(path)`
without source objects. The returned image contains the uncalibrated
preview. In Shiny, load such a file in an empty session. Linked returns
require the original image and mask in the session.

## 3. Training data, StarDist training and prediction

### Collect independent fields

The example uses different synthetic fields with known labels. In
practice, keep the test subjects separate from model development and
label them independently. Use a pseudonymous subject ID across all
slides and fields from the same subject. Image and subject IDs travel
with the model manifest.

``` r

field <- function(i) {
  key <- paste0("field-", i)
  x <- matrix(seq_len(64 * 64) / 4096, 64, 64)
  labels <- matrix(0L, 64, 64)
  labels[(row(x) - 16 - i)^2 + (col(x) - 17)^2 <= 8^2] <- 1L
  labels[(row(x) - 44)^2 + (col(x) - 48 + i)^2 <= 9^2] <- 2L
  image <- new_sg_image(x + 2 * (labels > 0), channels = "Nuclei", id = key)
  list(image = image, mask = new_sg_mask(labels, image_id = key))
}
pairs <- list()
for (i in seq_len(6)) {
  f <- field(i)
  # Only the synthetic example has known reference geometry.
  known <- sg_review_mask(f$mask, reviewer = "Synthetic example")
  part <- c(rep("train", 4), "validation", "test")[i]
  pairs <- sg_hitl_add(pairs, f$image, known, paste0("S", i), part)
}
ts <- sg_hitl_prepare(pairs, tile_size = 64L)
ts
#> <sg_training_set> dataset-b71acd55912380d9: 6 tiles (instance)
#> Splits: test=1, train=4, validation=1
sg_validate_training_manifest(ts)
#> <sg_validation_report>: ok
#> schema: ok
#> split_leakage: ok
#> tile_bounds: ok
#> dataset_digest: ok
#> tile_payloads: ok
counts <- ts$manifest$split$tile_counts
if (counts$train != 4L || counts$validation != 1L || counts$test != 1L) {
  cli::cli_abort("Unexpected split counts in the synthetic collection.")
}
```

Each image needs an approved, non-empty instance mask. Positive labels
identify individual connected objects. A foreground mask that merges two
separate nuclei under one ID is rejected.

``` r

binary <- new_sg_mask(ifelse(f$mask$labels > 0L, 1L, 0L))
try(sg_dataset_manifest(list(list(image = f$image, mask = binary,
                                  subject_id = "A")), tile_size = 32L))
#> Error in .sg_assert_training_mask(msk, mask_type, i) : 
#>   Pair 1: the mask looks like a foreground/background mask, not an
#> instance mask.
#> ✖ 1 instance label(s) consist of several disconnected parts (e.g. 1)
#> ℹ Instance training needs a unique positive id per object and background 0
#>   (split objects with sg_cleanup_labels(disconnected = 'split') after checking
#>   them).
```

Use
[`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md)
directly for other training designs. The optional `group_splits`
argument accepts fixed assignments such as
`c(S1 = "train", S2 = "validation")`. With fixed assignments, an
existing subject retains its split as new subjects arrive.

### Train, inspect and correct the next field

StarDist training requires Python with `stardist` and `tensorflow`.
Inspect the tile counts first. Training uses complete tiles containing
instances. Validation tiles determine the detection thresholds. Test
tiles are excluded from fitting and threshold selection. A short run on
these shapes only checks that the software works.

``` r

fit <- sg_hitl_train(pairs, save_path = "round-01", tile_size = 64L,
                     n_epochs = 4L, steps_per_epoch = 8L)
sg_package_model(fit, "round-01.segmantR", overwrite = FALSE)
loaded <- sg_load_model("round-01.segmantR", allow_legacy = FALSE)
next_image <- field(7)$image
proposal <- sg_hitl_propose(loaded, next_image, "next.masque")
stopifnot(sg_mask_status(proposal)$status == "staged")
saveRDS(list(image = next_image, mask = proposal), "next-source.rds")
```

Correct the file on the tablet and save the result as `edited.masque`.
Inspect it in a dedicated local Shiny session. Choose **Mark candidate
as reviewed** only after checking the whole field. Set the subject ID to
`S7`, select **train**, then **Add reviewed image**. Choose **Finish and
return pairs to R** before closing the session. The collection is kept
in memory until you save it.

``` r

original <- readRDS("next-source.rds")
back <- sg_import_masque("edited.masque", original$image, original$mask)
updated <- shiny::runApp(sg_app(back, training_pairs = pairs))
saveRDS(updated, "reviews-02.rds")
fit2 <- sg_hitl_train(updated, save_path = "round-02", tile_size = 64L)
```

Alternatively, after visual inspection in R, approve the revision you
inspected and add the reviewed pair explicitly.

``` r

revision <- sg_mask_revision(back$mask)
sg_plot_overlay(back$image, back$mask)
# Continue only after checking this revision.
approved <- sg_review_mask(back$mask, expected_revision = revision)
updated <- sg_hitl_add(pairs, back$image, approved, "S7", "train")
```

To start an annotation campaign from pretrained fluorescence weights,
use `sg_hitl_propose("2D_versatile_fluo", image, channel = 1L)` on a
nuclear channel. StarDist may download the model when first used. Set
`base_model = "2D_versatile_fluo"` in
[`sg_hitl_train()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
to fine-tune those weights. Verify that no pretrained model used the
independent evaluation images for fitting.

To correct a field that is already in the collection, retain its
revision before editing. Review the corrected mask in R, then update
just that field.

``` r

field <- updated[[1L]]
before <- field$annotation_revision
# Inspect and approve a correction to field$mask on field$image first.
revised <- sg_hitl_replace(updated, field$image, corrected, before)
saveRDS(revised, "reviews-03.rds")
```

Each round fits a model on the cumulative collection. When the model and
thresholds are fixed, compare predictions with independent references.
Report the number of subjects and fields along with the scores.

``` r

held_out <- Filter(function(p) p$split == "test", updated)
scores <- lapply(held_out, function(p) {
  predicted <- sg_hitl_propose(fit2, p$image)
  sg_evaluate_segmentation(predicted, p$mask)
})
```

## 4. QuPath and StarDist

[`sg_stardist_parameter_map()`](https://cttir.github.io/segmantR/reference/sg_stardist_parameter_map.md)
documents the correspondence between each protocol parameter and the
QuPath StarDist extension, including parameters that cannot be honoured:

``` r

map <- sg_stardist_parameter_map("stardist.2d.v1", "qupath",
                                 normalize_scope = "tile",
                                 normalize_low = 1, normalize_high = 99)
map[, c("parameter", "target_option", "status")]
#> # A tibble: 16 × 3
#>    parameter               target_option                 status        
#>    <chr>                   <chr>                         <chr>         
#>  1 channel                 channels                      mapped        
#>  2 channel_name            channels                      not_applicable
#>  3 wavelength_nm           channels                      not_applicable
#>  4 wavelength_tolerance_nm <export>                      runner        
#>  5 model                   StarDist2D.builder(modelPath) not_applicable
#>  6 prob_thresh             threshold                     mapped        
#>  7 nms_thresh              NA                            approximated  
#>  8 normalize_low           normalizePercentiles          mapped        
#>  9 normalize_high          normalizePercentiles          mapped        
#> 10 normalize_scope         <builder choice>              mapped        
#> 11 pixel_size_um           pixelSize                     mapped        
#> 12 tile_size               tileSize                      mapped        
#> 13 include_probability     includeProbability            mapped        
#> 14 cell_expansion_um       cellExpansion                 mapped        
#> 15 create_annotations      createAnnotations             mapped        
#> 16 classification          classify                      mapped
```

A QuPath program contains `run.json`, the Groovy templates and hashed
resources. segmantR never starts QuPath itself.

``` r

calibrated <- img
calibrated$resolution <- list(x_um = 0.5, y_um = 0.5)
prog <- sg_export_qupath(run$mask, file.path(tempdir(), "qupath-import"),
                         image = calibrated, image_name = "nuclei.tif",
                         save_policy = "project", overwrite = TRUE)
prog$commands
#> $import
#> [1] "QuPath script --project=<project.qpproj> --image=\"nuclei.tif\" --args=run.json --save segmantR_import.groovy"
#> 
#> $export
#> [1] "QuPath script --project=<project.qpproj> --image=\"nuclei.tif\" --args=run_export.json segmantR_export.groovy"
```

For StarDist in QuPath, pass a model file (`.pb`, SavedModel or
bioimage.io) and an image describing the binding, then run the template
headless or from the Script Editor and import the results:

``` r

sd <- sg_export_qupath("stardist.2d.v1", "qupath-stardist",
                       image = calibrated, image_name = "nuclei.tif",
                       model = "dsb2018_heavy_augment.pb",
                       normalize_scope = "tile", normalize_low = 1,
                       normalize_high = 99, pixel_size_um = 0.5,
                       save_policy = "project")
# In a shell, from qupath-stardist/:
#   QuPath script --project=project.qpproj --image="nuclei.tif" \
#     --args=run.json --save segmantR_stardist.groovy
back <- sg_import_qupath("qupath-stardist/out", image = calibrated,
                         expected_run_id = sd$run$run_id)
back$qupath$agreement
```

## 5. Capabilities

``` r

caps <- sg_interchange_capabilities()
vapply(caps$profiles, function(p) p$status, character(1))
#>                    I0                    I1                   app 
#>           "supported"           "supported"             "planned" 
#>               control              datasets                models 
#>             "planned"           "supported"           "supported" 
#> partner_hyperannotatR      partner_qupflowR       qupath_programs 
#>             "planned"             "planned"             "planned" 
#>       stardist_python       stardist_qupath 
#>         "unavailable"             "planned"
```

See `system.file("interop", "INTEROP.md", package = "segmantR")` for the
full contract, migration notes and security boundaries.

## Compare foreground over time

A change in projected foreground may reflect motion or a different
sensor view. For a diagnostic on a fixed grid, compare the same
segmentation settings on the intersection of valid pixels. The two
signals described above are used to construct a synthetic pair of
consecutive frames. Each frame has its own mask and recorded capture
time.

``` r

pair <- block
pair$frames <- data.frame(
  frame_id = c("demo-a", "demo-b"), slot = 1:2, time = c(0, 0.1),
  acquisition_id = "demo", sequence_id = "take-1",
  clock_id = "device", segment = 1L, timing_quality = c("start", "ordered")
)
masks <- lapply(pair$frames$slot, function(slot) {
  sg_segment_threshold(
    sg_from_hsi_block(pair, slot), channel = 1L, min_area = 5L,
    morphology = list(open = 0L, fill_holes = FALSE)
  )
})
agreement <- sg_temporal_consistency(
  pair, masks, min_coverage = 0.95, max_interval = 0.15
)
agreement[c("status", "common", "excluded", "dice", "changed_fraction")]
#>   status common excluded      dice changed_fraction
#> 1     ok   1932       12 0.3782506        0.1361284
check_hsi(agreement$status == "ok", agreement$excluded == 12L)
```

Choosing a threshold after looking at disagreement biases the
comparison. Specify timing and coverage limits in the study protocol and
retain every unscored pair in the denominator when summarising
availability. A missing mask is represented by a `NULL` entry in the
list. Never renumber original slots to bridge a gap. Assess object
identity and anatomical accuracy with separate reference annotations.
