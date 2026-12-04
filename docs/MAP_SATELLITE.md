# Satellite map configuration

The Android field map uses MapLibre GL with an Esri World Imagery raster basemap. It is intentionally satellite imagery only; no street-map fallback is displayed.

## Build configuration

Obtain an ArcGIS Location Platform API key under an account whose license permits the intended internal/business use. Pass it at build time:

```bash
flutter pub get
flutter run --dart-define=ARCGIS_API_KEY=YOUR_ARCGIS_API_KEY
```

For a release build, inject the key through the protected CI/CD secret store and pass the same `--dart-define` at build time. Do not commit the key to source control, README files, or app assets. Restrict the key to the required basemap service and configure usage limits/monitoring in ArcGIS. A key embedded in a mobile binary can be extracted; service-side restrictions and monitoring are therefore mandatory.

## Attribution

The map displays Esri imagery attribution in the map viewport. Provider attribution can vary by location and imagery vintage; the production implementation must preserve the applicable Esri/data-provider attribution.

## Licensing and offline behavior

The imagery service is a metered/licensed service. Confirm the organization's ArcGIS terms and pricing before production rollout. This implementation does not bulk-download, pre-cache, export, or redistribute imagery tiles. MapLibre's incidental runtime cache is not an offline-map entitlement. Offline satellite regions require a separately approved data package/license and must not be enabled by scraping the online tile endpoint.

## Data behavior

Meter markers come only from the authenticated `/api/v1/map/meters` endpoint and require `subscribers.read`. No coordinates are generated for meters with missing/invalid coordinates. The initial camera center is approximate and is not an official boundary or meter location. The current query window is a broad Al Mokha-area viewport; refine the server query to the actual visible map bounds in the next map iteration.
