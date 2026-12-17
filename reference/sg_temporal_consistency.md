# Measure foreground agreement between adjacent spectral frames

Measure foreground agreement between adjacent spectral frames

## Usage

``` r
sg_temporal_consistency(block, masks, min_coverage = 1, max_interval = Inf)
```

## Arguments

- block:

  A plain list with values and logical valid arrays in row, column,
  band, slot order, spatial and band_valid masks, frame and band tables,
  quantity, provenance and geometry.

- masks:

  List in block order. Each element is an instance mask made directly
  from the corresponding
  [`sg_from_hsi_block()`](https://cttir.github.io/segmantR/reference/sg_from_hsi_block.md)
  image with all selected bands. Use `NULL` for a missing mask to retain
  the gap.

- min_coverage:

  Required common fraction of the full image grid. The default requires
  complete support. Zero still requires at least one common pixel.

- max_interval:

  Largest accepted elapsed time in the units of `block$frames$time`. Set
  this from the acquisition protocol.

## Value

A data frame with one row per neighbouring pair. `common`, `unknown` and
`excluded` partition the grid using joint logical support (a known
exclusion takes precedence). `coverage` is common pixels divided by all
pixels. Dice, Jaccard and changed fraction use only common pixels. Both
foregrounds empty gives `status = "empty"`. All non-`"ok"` rows have
missing scores. Slots, frame identifiers and mask revisions are retained
for audit.

## Details

Use one fixed segmentation protocol on a common sensor grid. Each
provided mask is checked with
[`sg_instance_proposals()`](https://cttir.github.io/segmantR/reference/sg_from_hsi_block.md).
A pair requires consecutive original slots in one sequence, acquisition,
clock and segment, with increasing ordered times. Gaps and boundaries
are retained. Positive labels are foreground, irrespective of local ID.
Motion, exposure changes and model instability may all change agreement.
This diagnostic performs no registration, tracking or accuracy
assessment.
