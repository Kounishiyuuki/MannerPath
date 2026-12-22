# App Store marketing screenshots (iPhone)

Five framed images built from **real Release-build captures with production data**. Nothing is drawn into the
app screen: the template adds the brand background, headline and a CSS device bezel only.

## Regenerate

1. Put real captures in one folder:
   - `01-map.jpeg`, `03-list.jpeg`, `05-maps.jpeg`: iPhone Release build, production data (1206 × 2622,
     `StoreScreenshotCaptureUITests`, see `../README.md`).
   - `kanazawa-list.jpeg`, `kanazawa-map-dark.jpeg`: the same capture run with `TEST_RUNNER_MP_CAPTURE_QUERY`
     set to 金沢駅, light and dark appearance.
2. `./render.sh <capture folder> <output folder>` (Google Chrome in /Applications; uses a throwaway profile).
   A missing capture renders a labelled "撮影待ち" frame and is reported as `PLACEHOLDER`; never upload those.
   Output: `1320x2868/` (6.9-inch, optional) and `1206x2622/` (6.3-inch, required), JPEG without alpha,
   size-checked. App screens are only scaled down.
3. Check each headline against what its capture shows; edit `slides` in `template.html`.

Slides: 1 map · 2 destination list · 3 detail with directions · 4 another covered city · 5 dark mode.
Apple Watch and widget slides were left out: no real capture of them exists yet. The template still has a
`watch` layout; a real Watch capture can be added as a slide without redesign.

## Rules

- Copy describes the shown screen; no invented features, places or results.
- Location-finding, conditions and sources — never promotion of smoking.
- Brand colours come from the app icon (yellow gradient, near-black text).
