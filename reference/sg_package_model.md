# Package a trained model for sharing

Creates a `.segmantR` archive (ZIP format) containing model weights, a
`model_card.json`, and optionally training data.

## Usage

``` r
sg_package_model(
  trained_model,
  output_path,
  name = NULL,
  description = NULL,
  include_training_data = FALSE,
  format = c("segmantR", "cellpose", "both"),
  embed_weights = TRUE,
  license = NULL,
  overwrite = TRUE
)
```

## Arguments

- trained_model:

  An `sg_trained_model` object.

- output_path:

  Character. Path for the output archive file.

- name:

  Character or `NULL`. Human-readable model name.

- description:

  Character or `NULL`. Short description of the model.

- include_training_data:

  Logical. If `TRUE`, report a missing dataset manifest. The archive
  always includes an attached manifest, including image and subject
  identifiers. Training pixels stay outside the archive.

- format:

  Character. Archive format: `"segmantR"` (default), `"cellpose"`, or
  `"both"`.

- embed_weights:

  Logical; copy weights into the archive (default) or record them as a
  hashed reference relative to the archive directory.

- license:

  Optional licence list (`id`, `name`, `source`, `text`); defaults to
  `trained_model$license`.

- overwrite:

  Logical; replace an existing archive.

## Value

The output file path, returned invisibly.

## Details

The archive keeps relative paths and contains a versioned
`model_card.json` (schema `segmantR-model-card-v1`, still carrying the
fields written by segmantR 0.1.0), `runtime.json`,
`dataset_manifest.json` when the model has one, `license.json` when a
licence is given, the weights under `weights/` (or a hashed relative
reference when `embed_weights = FALSE`) and `checksums.sha256` covering
every file. Python environments are never copied into a bundle. Choose a
destination outside the source weights. External weights must reside
below the archive's parent directory. The archive is written and checked
before replacing an existing destination.

## Examples

``` r
# a dedicated directory with a stand-in weight file
weights <- file.path(tempfile("model"), "cellpose_weights")
dir.create(dirname(weights))
writeBin(as.raw(1:16), weights)
mdl <- new_sg_trained_model(
  model_path = weights,
  backend = "cellpose",
  base_model = "cyto3",
  training_metrics = list(n_epochs = 50L)
)
out <- sg_package_model(mdl, tempfile(fileext = ".segmantR"))
#> ✔ Model packaged to /tmp/RtmpR811Nc/file1f493e067ad4.segmantR.
```
