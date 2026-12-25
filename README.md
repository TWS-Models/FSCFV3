# FSCFV3 — Southern California FV3 Regional Forecast Model

FSCFV3 is the FV3-LAM successor to FSCWRF. The target production core is NOAA's Unified Forecast System (UFS) Short-Range Weather Application and its regional Finite-Volume Cubed-Sphere (FV3-LAM) model.

## Target configuration

- Regional domain: custom Southern California / Southwest domain, from the San Luis Obispo area to Yuma, Arizona, including adjacent Pacific waters
- Grid: 4.2-km nominal spacing, 200 × 180 native ESG grid
- Physics: FV3_HRRR convection-permitting configuration (custom 4.2-km pairing is experimental)
- Forecast length target: 168 hours (7 days)
- Initialization and lateral boundaries: GFS 0.25-degree GRIB2, 3-hourly
- GFS cycles: 00Z, 06Z, 12Z, and 18Z
- Delivery targets: GitHub Pages, forecast-hour imagery, interactive map layers, and live progress on the `live` branch

GFS supplies the regional model's initial conditions and evolving lateral boundaries. FV3-LAM integrates the atmosphere within the custom regional domain; it is not a global GFS forecast.

## Migration status

**In progress — the custom grid is configured but has not yet been generated or forecast-tested.** See [the grid configuration](config/socal_fv3.yaml) and [migration notes](docs/FV3_MIGRATION.md).

The production workflow still contains the WRF/WPS execution path. It must be replaced with the SRW/FV3 workflow and validated before this repository can be described as operational FV3.

## Upstream references

- [UFS SRW App v3.0.0 source](https://github.com/ufs-community/ufs-srweather-app/tree/ufs-srw-v3.0.0)
- [UFS SRW v3.0.0 user guide](https://ufs-srweather-app.readthedocs.io/en/release-public-v3.0.0/)
- [UFS Weather Model](https://github.com/ufs-community/ufs-weather-model)
- [UFS_UTILS](https://github.com/NOAA-EPIC/UFS_UTILS)
- [Unified Post Processor (UPP)](https://github.com/NOAA-EMC/UPP)
