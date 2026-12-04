# Rive assets

This directory is reserved for licensed `.riv` assets. No binary `.riv` file is included in this delivery: the execution environment had no network access and no Rive authoring/export tool, so fabricating a binary asset would be invalid. `RiveStatus` checks for `assets/rive/brand.riv` and safely renders a native Flutter fallback until a licensed asset is supplied. The Rive runtime dependency and integration point are present, but a real Rive animation is not yet delivered.
