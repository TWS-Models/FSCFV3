# FSCFV3 — Southwest U.S. FV3 Regional Forecast Model

FSCFV3 is the FV3-LAM successor to FSCWRF. The project is migrating from the WRF-ARW/WPS pipeline to NOAA's Unified Forecast System (UFS) Short-Range Weather Application and its regional Finite-Volume Cubed-Sphere (FV3-LAM) model.

## Target configuration

- Regional domain: Southwest United States and adjacent eastern Pacific waters
- Forecast length: 168 hours (7 days)
- Initialization: GFS 0.25-degree GRIB2
- Lateral boundary conditions: GFS through forecast hour 168
- GFS cycles: 00Z, 06Z, 12Z, and 18Z
- Boundary interval target: 3 hours
- Delivery targets: GitHub Pages, forecast-hour imagery, interactive map layers, and live progress on the `live` branch

GFS provides the regional model's initial conditions and evolving lateral boundaries. FV3-LAM then integrates the atmosphere within the regional domain; it is not a global GFS forecast and does not automatically inherit GFS forecast skill. The seven-day regional integration is experimental and will require stability, boundary, restart, and forecast-drift validation.

## Migration status

**In progress — FV3 is not running yet.** The `fv3-migration` branch is the migration workspace. The existing `main` branch remains the WRF-based implementation and is intentionally unchanged.

The migration baseline is the public UFS SRW application release `ufs-srw-v3.0.0`, with its pinned external dependencies recorded in [docs/FV3_MIGRATION.md](docs/FV3_MIGRATION.md). The next engineering milestone is to reproduce an official short SRW test case in a reproducible Linux build environment before adapting it to the Southwest domain and the experimental 168-hour target.

The existing WRF-specific Dockerfile, WPS preprocessing, `real.exe`/`wrf.exe` execution, and WRF NetCDF visualization code are not yet an FV3 pipeline and must be replaced or adapted before this branch can produce an FV3 forecast.

## Existing delivery design to preserve

- GitHub Pages forecast website
- Live run page and progress publishing through the `live` branch
- Forecast-hour plots and interactive Web-Mercator map tiles
- Parallel GFS GRIB2 download and validation where compatible with SRW input staging

## Upstream references

- [UFS SRW App v3.0.0 source](https://github.com/ufs-community/ufs-srweather-app/tree/ufs-srw-v3.0.0)
- [UFS SRW v3.0.0 user guide](https://ufs-srweather-app.readthedocs.io/en/release-public-v3.0.0/)
- [UFS Weather Model](https://github.com/ufs-community/ufs-weather-model)
- [UFS_UTILS](https://github.com/NOAA-EPIC/UFS_UTILS)
- [Unified Post Processor (UPP)](https://github.com/NOAA-EMC/UPP)

## Acknowledgment

The project originated from selected infrastructure and visualization code in [SCWRF](https://github.com/TemeculaWeatherTeen/SCWRF).
