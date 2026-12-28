# Package index

## Images

Create, read and inspect images, and synthetic example data.

- [`new_sg_image()`](https://cttir.github.io/segmantR/reference/new_sg_image.md)
  : Create a new sg_image object
- [`sg_read_image()`](https://cttir.github.io/segmantR/reference/sg_read_image.md)
  : Read an image file
- [`sg_read_window()`](https://cttir.github.io/segmantR/reference/sg_read_window.md)
  : Read a rectangular pixel window of one channel
- [`sg_read_field()`](https://cttir.github.io/segmantR/reference/sg_read_field.md)
  : Read a square multichannel field around a point
- [`sg_read_fields()`](https://cttir.github.io/segmantR/reference/sg_read_fields.md)
  : Read many square fields, for example cell galleries
- [`sg_read_envi()`](https://cttir.github.io/segmantR/reference/sg_read_envi.md)
  : Read an ENVI cube window into an sg_image
- [`sg_from_hsi_block()`](https://cttir.github.io/segmantR/reference/sg_from_hsi_block.md)
  [`sg_instance_proposals()`](https://cttir.github.io/segmantR/reference/sg_from_hsi_block.md)
  : Exchange a bounded spectral plane and its per-frame instance
  proposals
- [`sg_temporal_consistency()`](https://cttir.github.io/segmantR/reference/sg_temporal_consistency.md)
  : Measure foreground agreement between adjacent spectral frames
- [`sg_envi_info()`](https://cttir.github.io/segmantR/reference/sg_envi_info.md)
  : Read and validate an ENVI header without reading pixel data
- [`sg_image_channels()`](https://cttir.github.io/segmantR/reference/sg_image_channels.md)
  : List the channels of a multi-page microscopy TIFF
- [`sg_select_channel()`](https://cttir.github.io/segmantR/reference/sg_select_channel.md)
  : Select one analysis channel from an image
- [`sg_display_levels()`](https://cttir.github.io/segmantR/reference/sg_display_levels.md)
  : Display levels from positive and negative reference cells
- [`sg_display_range()`](https://cttir.github.io/segmantR/reference/sg_display_range.md)
  : Display range of fluorescence values
- [`sg_slide_display_ranges()`](https://cttir.github.io/segmantR/reference/sg_slide_display_ranges.md)
  : Slide-wide display ranges from sampled image blocks
- [`sg_example_image()`](https://cttir.github.io/segmantR/reference/sg_example_image.md)
  : Load a bundled example image
- [`sg_example_mask()`](https://cttir.github.io/segmantR/reference/sg_example_mask.md)
  : Load a bundled example mask

## Preprocessing

Normalisation, filtering and stain separation before segmentation.

- [`sg_preprocess()`](https://cttir.github.io/segmantR/reference/sg_preprocess.md)
  : Preprocess an image
- [`sg_stain_deconvolve()`](https://cttir.github.io/segmantR/reference/sg_stain_deconvolve.md)
  : Separate H&E stain channels by colour deconvolution

## Segmentation

Classical methods that run in R alone and optional deep learning
backends.

- [`sg_segment_threshold()`](https://cttir.github.io/segmantR/reference/sg_segment_threshold.md)
  : Threshold-based cell segmentation
- [`sg_segment_watershed()`](https://cttir.github.io/segmantR/reference/sg_segment_watershed.md)
  : Marker-controlled watershed segmentation
- [`sg_segment_propagate()`](https://cttir.github.io/segmantR/reference/sg_segment_propagate.md)
  : Voronoi propagation from nuclear seeds
- [`sg_segment_cellpose()`](https://cttir.github.io/segmantR/reference/sg_segment_cellpose.md)
  : Cellpose cell segmentation
- [`sg_segment_stardist()`](https://cttir.github.io/segmantR/reference/sg_segment_stardist.md)
  : StarDist cell segmentation
- [`sg_segment_mesmer()`](https://cttir.github.io/segmantR/reference/sg_segment_mesmer.md)
  : Mesmer (DeepCell) cell segmentation
- [`sg_setup_python()`](https://cttir.github.io/segmantR/reference/sg_setup_python.md)
  : Set up a Python environment for deep learning backends

## Masks and post-processing

Label masks, their clean-up, export and review status.

- [`new_sg_mask()`](https://cttir.github.io/segmantR/reference/new_sg_mask.md)
  : Create a new sg_mask object
- [`sg_cleanup_labels()`](https://cttir.github.io/segmantR/reference/sg_cleanup_labels.md)
  : Clean up a label mask
- [`sg_filter_cells()`](https://cttir.github.io/segmantR/reference/sg_filter_cells.md)
  : Filter cells by morphological criteria
- [`sg_merge_masks()`](https://cttir.github.io/segmantR/reference/sg_merge_masks.md)
  : Merge nuclear and cell body masks
- [`sg_mask_to_polygons()`](https://cttir.github.io/segmantR/reference/sg_mask_to_polygons.md)
  : Convert mask to polygon geometries
- [`sg_export_mask()`](https://cttir.github.io/segmantR/reference/sg_export_mask.md)
  : Export mask to file
- [`sg_mask_legend()`](https://cttir.github.io/segmantR/reference/sg_mask_legend.md)
  : Effective legend of a mask
- [`sg_stage_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md)
  [`sg_review_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md)
  [`sg_replace_mask()`](https://cttir.github.io/segmantR/reference/sg_mask_review.md)
  : Stage, review or replace masks
- [`sg_mask_revision()`](https://cttir.github.io/segmantR/reference/sg_mask_revision.md)
  : Content revision of a mask
- [`sg_mask_status()`](https://cttir.github.io/segmantR/reference/sg_mask_status.md)
  : Review state of a mask

## Features and evaluation

Per-cell measurements and agreement with a reference segmentation.

- [`sg_extract_features()`](https://cttir.github.io/segmantR/reference/sg_extract_features.md)
  : Extract per-cell features from an image and mask
- [`sg_extract_upper_mean()`](https://cttir.github.io/segmantR/reference/sg_extract_upper_mean.md)
  : Measure the upper tail of one channel within each object
- [`sg_evaluate_segmentation()`](https://cttir.github.io/segmantR/reference/sg_evaluate_segmentation.md)
  : Evaluate segmentation quality

## Visualisation

Figures of images, masks, features and metrics as ggplot2 objects.

- [`sg_plot_comparison()`](https://cttir.github.io/segmantR/reference/sg_plot_comparison.md)
  : Side-by-side comparison of two masks
- [`sg_plot_features()`](https://cttir.github.io/segmantR/reference/sg_plot_features.md)
  : Scatter plot of cell features
- [`sg_plot_mask()`](https://cttir.github.io/segmantR/reference/sg_plot_mask.md)
  : Render a mask as a coloured image
- [`sg_plot_metrics()`](https://cttir.github.io/segmantR/reference/sg_plot_metrics.md)
  : Bar chart of evaluation metrics
- [`sg_plot_overlay()`](https://cttir.github.io/segmantR/reference/sg_plot_overlay.md)
  : Overlay cell boundaries on an image

## Human-in-the-loop training

Annotation tasks, corrections, training data, models and model bundles.

- [`sg_create_annotation_task()`](https://cttir.github.io/segmantR/reference/sg_create_annotation_task.md)
  : Create an annotation task for human review
- [`sg_apply_corrections()`](https://cttir.github.io/segmantR/reference/sg_apply_corrections.md)
  : Apply manual corrections to a segmentation mask
- [`sg_hitl_add()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  [`sg_hitl_replace()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  [`sg_hitl_prepare()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  [`sg_hitl_train()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  [`sg_hitl_propose()`](https://cttir.github.io/segmantR/reference/sg_hitl_add.md)
  : Train a cell instance model from reviewed annotations
- [`sg_active_learning_loop()`](https://cttir.github.io/segmantR/reference/sg_active_learning_loop.md)
  : Prepare annotation tasks for caller-driven segmentation refinement
- [`sg_prepare_training_data()`](https://cttir.github.io/segmantR/reference/sg_prepare_training_data.md)
  : Prepare training data tiles
- [`sg_dataset_manifest()`](https://cttir.github.io/segmantR/reference/sg_dataset_manifest.md)
  : Describe a training dataset
- [`sg_validate_training_manifest()`](https://cttir.github.io/segmantR/reference/sg_validate_training_manifest.md)
  : Validate a training dataset manifest
- [`sg_train_cellpose()`](https://cttir.github.io/segmantR/reference/sg_train_cellpose.md)
  : Fine-tune a Cellpose model on user-corrected masks
- [`sg_train_stardist()`](https://cttir.github.io/segmantR/reference/sg_train_stardist.md)
  : Train a StarDist 2D model
- [`new_sg_trained_model()`](https://cttir.github.io/segmantR/reference/new_sg_trained_model.md)
  : Create a new sg_trained_model object
- [`sg_predict_model()`](https://cttir.github.io/segmantR/reference/sg_predict_model.md)
  : Predict with a trained model
- [`sg_load_model()`](https://cttir.github.io/segmantR/reference/sg_load_model.md)
  : Load a packaged segmantR model
- [`sg_package_model()`](https://cttir.github.io/segmantR/reference/sg_package_model.md)
  : Package a trained model for sharing
- [`sg_model_card()`](https://cttir.github.io/segmantR/reference/sg_model_card.md)
  : Display a formatted model card

## Protocols

Versioned declarative segmentation protocols and their runs.

- [`sg_protocol_get()`](https://cttir.github.io/segmantR/reference/sg_protocol_get.md)
  : Get a registered protocol
- [`sg_protocol_list()`](https://cttir.github.io/segmantR/reference/sg_protocol_list.md)
  : List registered segmentation protocols
- [`sg_protocol_run()`](https://cttir.github.io/segmantR/reference/sg_protocol_run.md)
  : Run a declarative segmentation protocol
- [`sg_protocol_schema()`](https://cttir.github.io/segmantR/reference/sg_protocol_schema.md)
  : Protocol schema and parameter specifications
- [`sg_protocol_validate()`](https://cttir.github.io/segmantR/reference/sg_protocol_validate.md)
  : Validate a protocol, optionally against an image and parameters

## Interchange and QuPath

The neutral interchange format, Masque files, asset inventories, QuPath
programs and the StarDist adapter.

- [`sg_export_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md)
  [`sg_import_masque()`](https://cttir.github.io/segmantR/reference/sg_export_masque.md)
  : Exchange an image and instance mask with Masque
- [`sg_export_interchange()`](https://cttir.github.io/segmantR/reference/sg_export_interchange.md)
  : Export to the neutral interchange format
- [`sg_import_interchange()`](https://cttir.github.io/segmantR/reference/sg_import_interchange.md)
  : Import interchange data
- [`sg_validate_interchange()`](https://cttir.github.io/segmantR/reference/sg_validate_interchange.md)
  : Validate interchange data
- [`sg_interchange_manifest()`](https://cttir.github.io/segmantR/reference/sg_interchange_manifest.md)
  : Build an interchange manifest
- [`sg_interchange_capabilities()`](https://cttir.github.io/segmantR/reference/sg_interchange_capabilities.md)
  : Interchange capability report
- [`sg_hash_assets()`](https://cttir.github.io/segmantR/reference/sg_hash_assets.md)
  : Hash, write or verify a bundle inventory
- [`sg_export_qupath()`](https://cttir.github.io/segmantR/reference/sg_export_qupath.md)
  : Export segmantR objects or a StarDist protocol for QuPath
- [`sg_import_qupath()`](https://cttir.github.io/segmantR/reference/sg_import_qupath.md)
  : Import QuPath results into segmantR
- [`sg_stardist_capabilities()`](https://cttir.github.io/segmantR/reference/sg_stardist_capabilities.md)
  : StarDist adapter capabilities
- [`sg_stardist_manifest()`](https://cttir.github.io/segmantR/reference/sg_stardist_manifest.md)
  : Describe a StarDist model for exchange
- [`sg_stardist_parameter_map()`](https://cttir.github.io/segmantR/reference/sg_stardist_parameter_map.md)
  : Map StarDist protocol parameters to Python or QuPath

## Regions of interest

Construct and measure individual ROIs.

- [`sg_roi`](https://cttir.github.io/segmantR/reference/sg_roi.md) :
  Histology ROI objects
- [`sg_roi_area()`](https://cttir.github.io/segmantR/reference/sg_roi_area.md)
  : ROI area
- [`sg_roi_bbox()`](https://cttir.github.io/segmantR/reference/sg_roi_bbox.md)
  : ROI bounding box
- [`sg_roi_centroid()`](https://cttir.github.io/segmantR/reference/sg_roi_centroid.md)
  : ROI centroid
- [`sg_roi_circle()`](https://cttir.github.io/segmantR/reference/sg_roi_circle.md)
  : Create a circular ROI
- [`sg_roi_ellipse()`](https://cttir.github.io/segmantR/reference/sg_roi_ellipse.md)
  : Create an elliptical ROI
- [`sg_roi_freehand()`](https://cttir.github.io/segmantR/reference/sg_roi_freehand.md)
  : Create a freehand ROI
- [`sg_roi_from_geojson()`](https://cttir.github.io/segmantR/reference/sg_roi_from_geojson.md)
  : Convert a GeoJSON feature to an ROI
- [`sg_roi_from_sf()`](https://cttir.github.io/segmantR/reference/sg_roi_from_sf.md)
  : Create an ROI from an existing sf geometry
- [`sg_roi_point()`](https://cttir.github.io/segmantR/reference/sg_roi_point.md)
  : Create a point ROI
- [`sg_roi_polygon()`](https://cttir.github.io/segmantR/reference/sg_roi_polygon.md)
  : Create a polygon ROI
- [`sg_roi_rect()`](https://cttir.github.io/segmantR/reference/sg_roi_rect.md)
  : Create a rectangular ROI

## ROI geometry

Set operations, predicates, transformations and geometry checks.

- [`sg_roi_buffer()`](https://cttir.github.io/segmantR/reference/sg_roi_buffer.md)
  : Buffer an ROI
- [`sg_roi_check_containment()`](https://cttir.github.io/segmantR/reference/sg_roi_check_containment.md)
  : Check cross-layer containment
- [`sg_roi_check_geometry()`](https://cttir.github.io/segmantR/reference/sg_roi_check_geometry.md)
  : Check the geometry of every ROI in a project
- [`sg_roi_clamp()`](https://cttir.github.io/segmantR/reference/sg_roi_clamp.md)
  : Clip an ROI to image bounds
- [`sg_roi_contains()`](https://cttir.github.io/segmantR/reference/sg_roi_contains.md)
  : Test whether points fall inside an ROI
- [`sg_roi_distance()`](https://cttir.github.io/segmantR/reference/sg_roi_distance.md)
  : Distance between two ROIs
- [`sg_roi_fix_geometry()`](https://cttir.github.io/segmantR/reference/sg_roi_fix_geometry.md)
  : Repair the geometry of a project
- [`sg_roi_flip_y()`](https://cttir.github.io/segmantR/reference/sg_roi_flip_y.md)
  : Flip an ROI's y-axis
- [`sg_roi_overlaps()`](https://cttir.github.io/segmantR/reference/sg_roi_overlaps.md)
  : Test whether two ROIs intersect
- [`sg_roi_rescale()`](https://cttir.github.io/segmantR/reference/sg_roi_rescale.md)
  : Rescale an ROI between pyramid levels
- [`sg_roi_ring()`](https://cttir.github.io/segmantR/reference/sg_roi_ring.md)
  : Ring (annulus) along an ROI margin
- [`sg_roi_rois_overlap()`](https://cttir.github.io/segmantR/reference/sg_roi_rois_overlap.md)
  : Pairwise ROI overlaps within a layer
- [`sg_roi_union()`](https://cttir.github.io/segmantR/reference/sg_roi_setops.md)
  [`sg_roi_intersect()`](https://cttir.github.io/segmantR/reference/sg_roi_setops.md)
  [`sg_roi_difference()`](https://cttir.github.io/segmantR/reference/sg_roi_setops.md)
  [`sg_roi_symdiff()`](https://cttir.github.io/segmantR/reference/sg_roi_setops.md)
  : Set operations on ROIs
- [`sg_roi_simplify()`](https://cttir.github.io/segmantR/reference/sg_roi_simplify.md)
  : Simplify an ROI
- [`sg_roi_snap()`](https://cttir.github.io/segmantR/reference/sg_roi_snap.md)
  : Snap ROI vertices to a grid
- [`sg_roi_transform()`](https://cttir.github.io/segmantR/reference/sg_roi_transform.md)
  : Transform an ROI between pyramid levels using real image dimensions

## ROI layers and projects

Group ROIs into styled layers and projects bound to an image frame.

- [`sg_roi_frame()`](https://cttir.github.io/segmantR/reference/sg_roi_frame.md)
  : Declare the coordinate frame for histology ROIs
- [`sg_roi_dims()`](https://cttir.github.io/segmantR/reference/sg_roi_dims.md)
  : Image dimensions at a pyramid level
- [`sg_roi_layer()`](https://cttir.github.io/segmantR/reference/sg_roi_layer.md)
  : Create a layer
- [`sg_roi_layer_add()`](https://cttir.github.io/segmantR/reference/sg_roi_layer_add.md)
  : Add an ROI to a layer
- [`sg_roi_layer_n()`](https://cttir.github.io/segmantR/reference/sg_roi_layer_n.md)
  : Number of ROIs in a layer
- [`sg_roi_layer_remove()`](https://cttir.github.io/segmantR/reference/sg_roi_layer_remove.md)
  : Remove an ROI from a layer
- [`sg_roi_layer_rois()`](https://cttir.github.io/segmantR/reference/sg_roi_layer_rois.md)
  : Layer ROI table
- [`sg_roi_style()`](https://cttir.github.io/segmantR/reference/sg_roi_style.md)
  : Layer style
- [`sg_roi_add_layer()`](https://cttir.github.io/segmantR/reference/sg_roi_add_layer.md)
  : Add a layer to a project
- [`sg_roi_add_roi()`](https://cttir.github.io/segmantR/reference/sg_roi_add_roi.md)
  : Add an ROI to a project layer
- [`sg_roi_layers()`](https://cttir.github.io/segmantR/reference/sg_roi_layers.md)
  : Layer summary table
- [`sg_roi_project()`](https://cttir.github.io/segmantR/reference/sg_roi_project.md)
  : Create an annotation project
- [`sg_roi_remove_layer()`](https://cttir.github.io/segmantR/reference/sg_roi_remove_layer.md)
  : Remove a layer from a project
- [`sg_roi_remove_roi()`](https://cttir.github.io/segmantR/reference/sg_roi_remove_roi.md)
  : Remove an ROI from a project
- [`sg_roi_rois()`](https://cttir.github.io/segmantR/reference/sg_roi_rois.md)
  : Query the ROIs of a project
- [`sg_roi_summary()`](https://cttir.github.io/segmantR/reference/sg_roi_summary.md)
  : Summarise a project
- [`sg_roi_validate()`](https://cttir.github.io/segmantR/reference/sg_roi_validate.md)
  : Validate a project's invariants

## ROI masks

Rasterise ROIs to binary, labelled and multiclass masks.

- [`sg_roi_mask()`](https://cttir.github.io/segmantR/reference/sg_roi_mask.md)
  : Rasterise ROIs to a mask
- [`sg_roi_mask_boundary()`](https://cttir.github.io/segmantR/reference/sg_roi_mask_boundary.md)
  : Object boundaries of a mask
- [`sg_roi_mask_derive()`](https://cttir.github.io/segmantR/reference/sg_roi_mask_derive.md)
  : Derive a training mask from layer masks
- [`sg_roi_mask_legend()`](https://cttir.github.io/segmantR/reference/sg_roi_mask_legend.md)
  : Legend of a mask
- [`sg_roi_mask_preview()`](https://cttir.github.io/segmantR/reference/sg_roi_mask_preview.md)
  : Downsampled preview of a mask
- [`sg_roi_mask_stack()`](https://cttir.github.io/segmantR/reference/sg_roi_mask_stack.md)
  : Stack per-layer masks into a 3D array
- [`sg_roi_mask_stats()`](https://cttir.github.io/segmantR/reference/sg_roi_mask_stats.md)
  : Per-value statistics of a mask

## ROI import and export

GeoJSON and QuPath files.

- [`sg_roi_read_geojson()`](https://cttir.github.io/segmantR/reference/sg_roi_read_geojson.md)
  : Read ROIs from a GeoJSON file
- [`sg_roi_read_qupath()`](https://cttir.github.io/segmantR/reference/sg_roi_read_qupath.md)
  : Read ROIs from a QuPath GeoJSON file
- [`sg_roi_write_geojson()`](https://cttir.github.io/segmantR/reference/sg_roi_write_geojson.md)
  : Write a project's ROIs to GeoJSON
- [`sg_roi_write_qupath()`](https://cttir.github.io/segmantR/reference/sg_roi_write_qupath.md)
  : Write a project's ROIs as QuPath GeoJSON

## Shiny application and canvas

The interactive correction application and its drawing widget.

- [`sg_app()`](https://cttir.github.io/segmantR/reference/sg_app.md) :
  Build the segmantR Shiny application
- [`sg_run_app()`](https://cttir.github.io/segmantR/reference/sg_run_app.md)
  : Launch the segmantR Shiny application
- [`sg_control_capabilities()`](https://cttir.github.io/segmantR/reference/sg_control_capabilities.md)
  : Control service capabilities (segmantR-control-v1)
- [`sg_canvas()`](https://cttir.github.io/segmantR/reference/sg_canvas.md)
  : Draw cell boundaries on a microscopy image
- [`sg_canvas_correct()`](https://cttir.github.io/segmantR/reference/sg_canvas_correct.md)
  : Apply a cell canvas correction
- [`sgCanvasOutput()`](https://cttir.github.io/segmantR/reference/sgCanvasOutput.md)
  [`renderSgCanvas()`](https://cttir.github.io/segmantR/reference/sgCanvasOutput.md)
  : Shiny bindings for the cell canvas

## Package

Package overview.

- [`segmantR`](https://cttir.github.io/segmantR/reference/segmantR-package.md)
  [`segmantR-package`](https://cttir.github.io/segmantR/reference/segmantR-package.md)
  : segmantR: Cell Segmentation for Histology with Human-in-the-Loop
  Training
