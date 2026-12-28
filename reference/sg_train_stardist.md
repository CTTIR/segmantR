# Train a StarDist 2D model

Trains a StarDist model on a prepared instance dataset. All data checks
run in R before Python is touched: the dataset must be an instance
dataset without split leakage, every training mask must be integer with
background 0 and one connected part per positive id, and the training
split must not be empty. Only then is the optional Python runtime
(`stardist`, `tensorflow`, `csbdeep` through reticulate) checked; when
it is missing an `sg_capability_error` with code
`CAPABILITY_UNAVAILABLE` and an installation hint is signalled.

## Usage

``` r
sg_train_stardist(
  training_data,
  base_model = NULL,
  n_epochs = 100L,
  steps_per_epoch = 100L,
  learning_rate = 3e-04,
  n_rays = 32L,
  grid = c(2L, 2L),
  normalize = c(1, 99.8),
  save_path = NULL,
  name = "stardist_model",
  model_card = list(),
  seed = 1L,
  verbose = TRUE,
  require_validation = TRUE
)
```

## Arguments

- training_data:

  An `sg_training_set` from
  [`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md)
  (in memory or on disk), or the path of a prepared dataset directory.

- base_model:

  Optional pretrained StarDist model name to fine-tune (e.g.
  `"2D_versatile_fluo"`); `NULL` trains from a new configuration.
  Fine-tuning copies its configuration and weights into a new model
  under `save_path`/`name`, preserving the pretrained architecture and
  cache.

- n_epochs, steps_per_epoch:

  Training length.

- learning_rate:

  Adam learning rate.

- n_rays:

  Number of radial directions (at least three) for a new model.
  Fine-tuning preserves the pretrained architecture.

- grid:

  Two positive powers of two for a new model's subsampling grid.

- normalize:

  Lower and upper percentiles from 0 to 100 for per-channel, per-tile
  normalisation. If the percentile limits coincide, use the observed
  range. Constant channels map to zero.

- save_path:

  Directory for the trained model (default: a temporary directory).

- name:

  Model name (one directory component below `save_path`). An existing
  model destination is rejected rather than overwritten.

- model_card:

  Model card fields (purpose, data_domain, limitations, license, ...),
  see
  [`new_sg_trained_model()`](https://cttir.github.io/segmantR/reference/new_sg_trained_model.md).

- seed:

  Non-negative integer seed for Python, NumPy and TensorFlow.

- verbose:

  Logical; print progress.

- require_validation:

  Require at least one included validation tile before starting Python.
  Defaults to `TRUE`. Set to `FALSE` only for training-only experiments.
  With no validation tiles this explicitly reuses the training data for
  monitoring and threshold selection. The model card then reports the
  evaluation split as `"train"`.

## Value

An `sg_trained_model` with backend `"stardist"`, the dataset manifest,
runtime description and evaluation metrics (validation split thresholds
when available). The model path contains saved configuration and
weights, and the requested learning rate applies to both new models and
fine-tuning.

## Details

The manifest is checked across all groups. Only training and validation
tile payloads are read. Use
[`sg_validate_training_manifest()`](https://cttir.github.io/segmantR/reference/sg_validate_training_manifest.md)
on the prepared directory for a full integrity check including test
data. StarDist uses unsigned 16-bit instances to compute radial targets.
For this computation each tile is numbered consecutively from one, up to
65,535 objects. Original labels and the manifest remain unchanged. New
models require complete tiles divisible by eight times the grid along
each axis. Recorded training settings take precedence over any
conflicting user-supplied model card fields.

## Examples

``` r
# \donttest{
img <- sg_example_image("fluorescence_nuclei")
msk <- sg_cleanup_labels(sg_example_mask("fluorescence_nuclei"),
                         disconnected = "split")
ts <- sg_prepare_training_data(
  list(list(image = img, mask = msk, subject_id = "A"),
       list(image = img, mask = msk, subject_id = "B")),
  tile_size = 32L, split = c(train = 0.5, validation = 0.5, test = 0)
)
# Requires Python stardist; otherwise a classified capability error:
try(sg_train_stardist(ts, n_epochs = 1L))
#> Error in .sg_abort_unavailable("StarDist training (Python stardist + tensorflow)",  : 
#>   StarDist training (Python stardist + tensorflow) is not available.
#> ℹ Install the Python packages 'stardist' and 'tensorflow'
#>   (sg_setup_python(backends = 'stardist')).
# }
```
