# Exchange a bounded spectral plane and its per-frame instance proposals

Slot numbers are one-based original positions. Conversion preserves
stored intensities. Shared validity and the native quality codes remain
separate. Derived ratios on checked blocks require calibrated values.
Restrict a proposal to one acquisition and a matching plane before
temporal association. Reference calibration requires verification
through hypervideoR. The image metadata retains per-band standard
uncertainties in hsi_uncertainty. Ratios and band means require a new
uncertainty model and omit this field.

## Usage

``` r
sg_from_hsi_block(block, slot_id = NULL, selection = NULL)

sg_instance_proposals(mask, image, slot = NULL)
```

## Arguments

- block:

  A plain list with values and logical valid arrays in row, column,
  band, slot order, spatial and band_valid masks, frame and band tables,
  quantity, provenance and geometry.

- slot_id:

  Original slot. Optional for a singleton.

- selection:

  Unique positions in the selected band table.

- mask:

  An instance mask in the image grid.

- image:

  A checked spectral image or channel derived from it.

- slot:

  Optional expected original slot number.

## Value

An sg_image or a portable proposal list containing the original instance
labels, usable support, clipping, frame identity and revision. Proposals
carry source provenance, quantity, tri-state `support` and a binary
`valid` mask that excludes unknowns. Native support allows descriptive
segmentation only. Review each proposal separately.
