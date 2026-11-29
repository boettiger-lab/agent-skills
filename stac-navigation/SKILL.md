---
name: stac-navigation
description: Use when browsing, querying, or reasoning about what datasets exist in a STAC catalog — especially before concluding a dataset is missing or absent. Triggers include STAC browser URLs, s3 stac-collection.json links, or any question about what data is available in a catalog.
---

# STAC catalog navigation

**Never conclude a dataset is missing until you have walked the tree from the root catalog
down.** Stopping at a sub-collection and declaring something absent is the usual failure.

1. Fetch the root catalog and list all its `child` links.
2. If you were given a sub-collection, also follow its `parent` and `root` links. A dataset
   can be a direct child of the root without being linked from a related sub-collection, so
   check both before concluding anything.

The lab's root catalog is `https://s3-west.nrp-nautilus.io/public-data/stac/catalog.json`.
Sub-collections such as `public-high-seas/stac-collection.json` are children of it.

A STAC Browser URL wraps the JSON address, so fetch the part after `#/external/`:

```
https://radiantearth.github.io/stac-browser/#/external/s3-west.nrp-nautilus.io/public-data/stac/catalog.json
→ https://s3-west.nrp-nautilus.io/public-data/stac/catalog.json
```
