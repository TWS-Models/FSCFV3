# FSCWRF — Southwest U.S. Forecast Model

FSCWRF is a separate WRF-ARW regional modeling project based on selected SCWRF infrastructure. It is designed for a 10 km Southwest U.S. domain and four GFS-initialized cycles per day (00Z, 06Z, 12Z, 18Z).

## Target configuration

- Domain: Southwest United States
- Projection: Lambert conformal
- Grid spacing: 10,000 m
- Forecast cycles: 00Z, 06Z, 12Z, 18Z
- Forecast length: 384 hours (16 days)
- Driver: NOAA GFS GRIB2 initial and lateral boundary conditions
- Model: WRF-ARW

This is a regional WRF forecast driven by GFS, not the operational global GFS model. It will not provide global coverage or automatically inherit GFS forecast skill. Long-range regional WRF forecasts require careful validation and may develop substantial drift.

## Development status

The repository is being separated from SCWRF's HRRR-specific workflow. The boundary stream is planned at 12-hour intervals: GFS 0.25-degree output is available every 3 hours through forecast hour 240 and every 12 hours beyond that through hour 384. FSCWRF therefore selects f000, f012, ..., f240, f252, ..., f384, giving WPS and WRF a constant 43,200-second boundary interval. This intentionally sacrifices some early-range boundary updates to keep the full 16-day stream consistent.

The downloader now uses NOAA NOMADS to request a regional GRIB2 subset rather than downloading the full global GFS files. The default subset is 125°W–94°W and 20°N–49°N, with a 10-second pause between requests as NOMADS requests. The downloader and resulting GRIB files still need an end-to-end test with WPS. The 384-hour WRF integration, output publishing, and long-range validation are not yet operational.

### Physics approach

The WRF physics are being configured to approximate the GFS v16 family where WRF has comparable schemes: Thompson microphysics, RRTMG radiation, the GFS scale-aware SAS cumulus option, the GFS surface-layer option, Noah-MP land surface, and MYNN boundary-layer turbulence as an approximation to GFS's TKE-EDMF treatment. This is not an exact port of GFS physics or its FV3 dynamical core. WRF's vertical coordinate, dynamics, and physics implementation remain different.

Static WPS geography must be generated for the FSCWRF domain; SCWRF's Southern California `geo_em.d01.nc` must not be reused.

## Acknowledgment

FSCWRF reuses selected infrastructure and visualization code from [SCWRF](https://github.com/TemeculaWeatherTeen/SCWRF).