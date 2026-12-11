# imageFieldRegistration

The `imageFieldRegistration` document class records how the images of
**one epoch** of an imaging element sit in a larger group of imaging
fields: the depth of the field, the offset of the imaging location in the
group, and the drift of the first frame of the epoch.

It is what is needed to draw the regions of interest (`imageROI`
documents) of several imaging locations, for example several depths of a
two-photon stack, in one coordinate system, and to draw the regions of
interest of an epoch on top of the frames of that epoch.

## Dependencies

- `image_element_id`: the imaging element (probe) of the epoch.

The epoch is named by the `epochid` superclass.

## Fields

- `group_name`: the name of the group of fields that share a coordinate
  system (for example, the name of an analyzetpstack stack).
- `reference_epochid`: the reference epoch of the imaging location.
- `depth`, `depth_units`: the depth of the field.
- `offset_x`, `offset_y`: the offset of the imaging location in the group.
- `initial_drift_x`, `initial_drift_y`: the drift of the first frame of
  the epoch with respect to the frame that the regions of interest are
  drawn in.
- `has_drift_correction`: 0 if no drift correction was available, in
  which case the initial drift is 0 because it is not known.
- `coord_units`: the units of the offsets and drifts.

## Convention

For a point at `x` in the `imageROI` documents of this epoch:

- its position in the first frame of the epoch is `x - initial_drift_x`;
- its position in the coordinates of the group is
  `x - initial_drift_x - offset_x`.

The same holds for `y`.
