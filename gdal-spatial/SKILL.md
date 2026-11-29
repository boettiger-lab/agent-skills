---
name: gdal-spatial
description: "Use when inspecting or converting geospatial files with GDAL/OGR (ogrinfo, ogr2ogr, gdalwarp), especially remote GDB, GPKG, Shapefile, GeoTIFF or GeoParquet on S3 or HTTPS: choosing /vsicurl/ or /vsis3/, converting s3:// URLs, linearizing curved geometries, or deciding between GDAL and DuckDB."
license: Apache-2.0
metadata:
  author: boettiger-lab
  version: "3.0"
---

# GDAL/OGR for remote geospatial data

## Remote paths

GDAL does not understand `s3://`. Convert the path to a VSI prefix:

```
s3://bucket/path/data.gdb
→ /vsicurl/https://s3-west.nrp-nautilus.io/bucket/path/data.gdb   # public, read-only, no credentials
→ /vsis3/bucket/path/data.gdb                                     # authenticated; the only one that writes
```

`/vsis3/` on NRP needs the endpoint and path-style settings:

```bash
export AWS_S3_ENDPOINT=rook-ceph-rgw-nautiluss3.rook   # inside a pod; see nrp-s3
export AWS_HTTPS=NO
export AWS_VIRTUAL_HOSTING=FALSE
```

The keys come from the pod's `aws` Secret. The Jupyter pod holds no S3 write key, so local
work reads public data through `/vsicurl/`. `/vsizip/` reads inside a remote zip by range
requests, and `/vsistdout/` streams output to another program.

## GDAL or DuckDB

Use GDAL to inspect and convert formats, and DuckDB's `read_parquet()` to query GeoParquet
(see `duckdb-spatial`). Check for the Parquet driver before relying on it
(`ogrinfo --formats | grep -i parquet`): current GDAL builds and
`ghcr.io/osgeo/gdal:ubuntu-full-latest` have it, but minimal builds may not.

## Recipes

```bash
# Always -so on a remote source; without it ogrinfo downloads every feature
ogrinfo -so -al /vsicurl/https://example.com/data.gdb

# GDB layer to GeoParquet; -unsetFid avoids Arrow type problems with GDB FIDs
ogr2ogr -f Parquet out.parquet /vsicurl/https://example.com/data.gdb "Layer" -unsetFid

# Stream to tippecanoe for PMTiles
ogr2ogr -f GeoJSONSeq /vsistdout/ /vsis3/bucket/data.gdb "Layer" \
  | tippecanoe -o out.pmtiles -l layer --drop-densest-as-needed --extend-zooms-if-still-dropping --force
```

## Curved geometries

GDB sources often contain MULTISURFACE or CURVEPOLYGON geometry that downstream tools reject.
Linearize while converting:

```bash
ogr2ogr -f GPKG -nlt CONVERT_TO_LINEAR -nlt PROMOTE_TO_MULTI out.gpkg in.gdb "Layer"
```

For large files with mixed geometry, two steps (GDB → GPKG → Parquet) are more reliable than one.
