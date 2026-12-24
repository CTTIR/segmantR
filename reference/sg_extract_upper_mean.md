# Measure the upper tail of one channel within each object

Computes a separate type-7 quantile in each positive label and averages
intensities at or above that threshold. Ties are retained, so the
selected fraction can exceed one minus the requested probability.
Unsupported or non-finite pixels never contribute. Support exclusions on
either the mask or the image are respected. Objects without usable
signal retain their ID and area with missing intensities. No calibration
is applied.

## Usage

``` r
sg_extract_upper_mean(image, mask, channel = 1L, prob = 0.75)
```

## Arguments

- image:

  An `sg_image`.

- mask:

  An `sg_mask` in the same frame and plane as `image`.

- channel:

  One channel name or one-based index.

- prob:

  Quantile probability in the closed interval from zero to one.

## Value

A tibble with one row per positive `cell_id`, total pixel `area`, usable
count `n_valid`, intensity `threshold`, selected count `n_upper` and
`upper_mean` in the channel's original units.

## See also

[`sg_extract_features()`](https://cttir.github.io/segmantR/reference/sg_extract_features.md)

## Examples

``` r
img <- new_sg_image(matrix(1:6, 2, 3))
msk <- new_sg_mask(matrix(c(1L, 1L, 0L, 3L, 3L, 3L), 2, 3))
sg_extract_upper_mean(img, msk)
#> # A tibble: 2 × 6
#>   cell_id  area n_valid threshold n_upper upper_mean
#>     <int> <int>   <int>     <dbl>   <int>      <dbl>
#> 1       1     2       2      1.75       1          2
#> 2       3     3       3      5.5        1          6
```
