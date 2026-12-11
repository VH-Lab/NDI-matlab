# imageROI

The `imageROI` document class records where a region of interest (for
example, a cell drawn on a two-photon image) is **in one epoch** of an
imaging element.

A region of interest that is followed over several recordings is
represented by one `ndi.element` (usually an `ndi.element.timeseries` of
type `roi` that holds the fluorescence signal) and by **one `imageROI`
document per epoch**. This is how a region can move, change shape, or
disappear from one epoch to the next: each epoch has its own outline,
pixel list and `present` flag.

## Dependencies

- `element_id`: the element that this region of interest belongs to.
- `image_element_id`: the imaging element (probe) on whose frames the
  region was drawn. May be empty if the images are not in the session.

The epoch is named by the `epochid` superclass.

## Fields

- `present`: 0 if the investigator marked the object as not visible in
  this epoch; the outline is then where it was last seen.
- `vertices_x`, `vertices_y`, `n_vertices`: the outline polygon.
- `centroid_x`, `centroid_y`: the center of the region.
- `pixel_indexes`, `image_size`: the pixels of the region as 1-based,
  column-major linear indexes into a frame of size `image_size`.
- `coord_space`, `coord_units`: the coordinate system (`image_pixel`:
  x counts columns and y counts rows of the frames, starting at 1).

## What it does NOT do

It does not store the signal of the region (that is in the epochs of
the element) and it does not describe three-dimensional regions or
regions with holes (`roi_format_version` 1).
