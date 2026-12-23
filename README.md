# FSCWRF — Southwest U.S. Forecast Model

FSCWRF is a separate WRF-ARW regional modeling project based on selected SCWRF infrastructure. It is designed for a 13 km Southwest U.S. domain and four GFS-initialized cycles per day (00Z, 06Z, 12Z, 18Z).

## Target configuration

- Domain: Southwest United States
- Projection: Lambert conformal
- Grid spacing: 13,000 m
- Forecast cycles: 00Z, 06Z, 12Z, 18Z
- Forecast length: 168 hours (7 days)
- Driver: NOAA GFS GRIB2 initial and lateral boundary conditions
- Model: WRF-ARW

This is a regional WRF forecast driven by GFS, not the operational global GFS model. It will not provide global coverage or automatically inherit GFS forecast skill. Long-range regional WRF forecasts require careful validation and may develop substantial drift.

## Development status

The repository is being separated from SCWRF's HRRR-specific workflow. GFS boundaries are read every 3 hours from f000 through f168.

The downloader uses NOAA NOMADS to request a regional GRIB2 subset rather than downloading the full global GFS files. The default subset is 125°W–94°W and 20°N–49°N, with a 10-second pause between requests. Forecast output is rendered into forecast-hour plots and interactive Web-Mercator map layers, then deployed to GitHub Pages. During a run, progress and completed frames are pushed to the repository's `live` branch, matching the SCWRF live-publishing pattern. End-to-end WPS/WRF execution and long-range forecast quality still require validation.

## Website publishing

- Completed forecast: [FSCWRF GitHub Pages](https://temeculaweatherteen.github.io/FSCWRF/)
- Live run: `/live.html`
- Interactive map: `/map/`
- The reflectivity layer is simulated WRF composite reflectivity, not an observed NEXRAD product.
- Enable Pages once in **Settings → Pages → Build and deployment → Source → GitHub Actions**.

### Physics approach

The WRF physics are being configured to approximate the GFS v16 family where WRF has comparable schemes: Thompson microphysics, RRTMG radiation, the GFS scale-aware SAS cumulus option, the MYNN surface layer, Noah-MP land surface, and MYNN boundary-layer turbulence as an approximation to GFS's TKE-EDMF treatment. This is not an exact port of GFS physics or its FV3 dynamical core. WRF's vertical coordinate, dynamics, and physics implementation remain different.

Static WPS geography must be generated for the FSCWRF domain; SCWRF's Southern California `geo_em.d01.nc` must not be reused.

## Acknowledgment

FSCWRF reuses selected infrastructure and visualization code from [SCWRF](https://github.com/TemeculaWeatherTeen/SCWRF).