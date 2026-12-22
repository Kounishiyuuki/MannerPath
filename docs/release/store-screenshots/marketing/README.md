# App Store marketing screenshots (iPhone)

Five framed images built from **real Release-build captures with production data**. Nothing is drawn into the
app screen: the template adds the brand background, headline and a CSS device bezel only.

## Regenerate

1. Capture the five screens (see `../README.md`, `StoreScreenshotCaptureUITests`) and name them
   `01-map.jpeg 02-search.jpeg 03-list.jpeg 04-source.jpeg 05-maps.jpeg` (1206 × 2622).
2. `./render.sh <capture folder> <output folder>` (needs Google Chrome in /Applications).
   It writes `1320x2868/` (6.9-inch, optional large set) and `1206x2622/` (6.3-inch, required medium set),
   JPEG without alpha, and fails on any size mismatch. Both sizes come from the same layout; the app screen is
   only ever scaled down inside the bezel.
3. Check the copy against what each capture actually shows before upload. Edit headlines in `template.html`.

## Rules

- Copy describes the shown screen; no invented features, places or results.
- Location-finding, conditions and sources — never promotion of smoking.
- Brand colours come from the app icon (yellow gradient, near-black text).
