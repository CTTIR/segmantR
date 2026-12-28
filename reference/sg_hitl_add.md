# Train a cell instance model from reviewed annotations

Collect reviewed image and mask pairs across annotation rounds. Prepare
tiles from the original intensities, train a single-channel StarDist
model and send editable predictions to Masque or
[`sg_app()`](https://cttir.github.io/segmantR/reference/sg_app.md) for
the next review.

## Usage

``` r
sg_hitl_add(pairs, image, mask, subject_id, split, channel = 1L)

sg_hitl_replace(pairs, image, mask, expected_revision)

sg_hitl_prepare(pairs, tile_size = 64L, destination = NULL)

sg_hitl_train(
  pairs,
  save_path,
  tile_size = 64L,
  n_epochs = 100L,
  steps_per_epoch = 100L,
  seed = 1L,
  base_model = NULL
)

sg_hitl_propose(
  model,
  image,
  path = NULL,
  name = "Cell proposal",
  channel = NULL
)
```

## Arguments

- pairs:

  A list returned by `sg_hitl_add()`. Start with
  [`list()`](https://rdrr.io/r/base/list.html).

- image:

  An original `sg_image`. For a Masque return, use its `image`.

- mask:

  A non-empty instance mask reviewed in R. Inspect the overlay before
  [`sg_review_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md).
  A device review alone does not qualify.

- subject_id:

  Pseudonymous subject identifier. Keep it the same for every field,
  crop, time point and slide from that subject.

- split:

  Exactly `"train"`, `"validation"` or `"test"`. Assign whole subjects
  before reviewing. Keep test subjects separate across rounds.

- channel:

  One-based index of the input channel. Its name must be unique and
  consistent across images. For a model proposal select the channel used
  for prediction. Channel order may vary. In `sg_hitl_propose()`, `NULL`
  uses the recorded name for a fitted model or the first channel for a
  pretrained model.

- expected_revision:

  Current annotation revision of the collected pair, recorded before
  editing. A stale revision prevents replacement.

- tile_size:

  Edge length in pixels, a multiple of 16. Incomplete border tiles and
  tiles without objects are excluded.

- destination:

  Optional new directory for the training dataset.

- save_path:

  Parent directory for the new `stardist_model` directory. Use a fresh
  directory for each round.

- n_epochs, steps_per_epoch, seed:

  Passed to
  [`sg_train_stardist()`](https://cttir.github.io/segmantR/reference/sg_train_stardist.md).

- base_model:

  Use `NULL` for a new network or `"2D_versatile_fluo"` to fine-tune the
  pretrained StarDist model for fluorescent nuclei.

- model:

  An `sg_trained_model` from `sg_hitl_train()`, the path to its trusted
  [`sg_package_model()`](https://cttir.github.io/segmantR/reference/sg_package_model.md)
  archive or `"2D_versatile_fluo"` for the first editable proposal.
  StarDist may download pretrained weights on first use.

- path:

  Optional new `.masque` file for the proposed mask.

- name:

  Non-identifying display name for Masque.

## Value

`sg_hitl_add()` and `sg_hitl_replace()` return an updated list of pairs.
`sg_hitl_prepare()` returns an `sg_training_set`. `sg_hitl_train()`
returns an `sg_trained_model`. `sg_hitl_propose()` returns a staged
`sg_mask` for the input image.

## Details

The collection retains the full images, review records and annotations.
Save it locally with [`saveRDS()`](https://rdrr.io/r/base/readRDS.html)
and reopen it in a trusted R session. Changes after collection
invalidate the pair. Subject assignments remain fixed when more fields
are added. Use pseudonymous image and group IDs because they also occur
in dataset manifests and packaged models. To correct an existing field,
review its replacement and call `sg_hitl_replace()` with the original
image. The subject, split, channel and position stay fixed. The pair
records prior revision IDs. Keep earlier collections to retain the
previous pixel masks.

Each round starts from the specified base and uses all included training
tiles. For an independent test, annotate the test fields without model
suggestions and verify that no pretrained model used them for fitting.
At least one separate validation subject is required. Test tiles are
reserved for independent assessment with
[`sg_evaluate_segmentation()`](https://cttir.github.io/segmantR/reference/sg_evaluate_segmentation.md).
The trainer uses per-tile percentiles. Proposals use the same percentile
levels over the whole selected plane and the recorded detection
thresholds. Save the proposed mask together with its original image for
[`sg_import_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md).
A prediction is always staged for review.

## See also

[`sg_export_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md),
[`sg_mask_status()`](https://cttir.github.io/segmantR/reference/sg_mask_status.md),
[`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md)

## Examples

``` r
# Two synthetic fields with known instance labels.
pairs <- list()
for (i in 1:2) {
  x <- matrix(seq_len(64 * 64) / 4096, 64, 64)
  labels <- (row(x) - 30)^2 + (col(x) - 20 * i)^2 < 64
  image <- new_sg_image(x + labels, id = paste0("field-", i))
  mask <- new_sg_mask(labels * 1L, image_id = image$id, status = "reviewed")
  pairs <- sg_hitl_add(pairs, image, mask, paste0("S", i),
                       c("train", "validation")[i])
}
dataset <- sg_hitl_prepare(pairs)
dataset$manifest$split$tile_counts
#> $test
#> [1] 0
#> 
#> $train
#> [1] 1
#> 
#> $validation
#> [1] 1
#> 
if (FALSE) { # \dontrun{
# Requires StarDist and TensorFlow. next_image is an unseen sg_image.
fit <- sg_hitl_train(pairs, save_path = "round-01")
proposed <- sg_hitl_propose(fit, next_image, path = "next.masque")
returned <- sg_import_masque("edited.masque", next_image, proposed)
sg_plot_overlay(returned$image, returned$mask)
} # }
```
