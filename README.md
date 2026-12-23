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

The repository is being separated from SCWRF's HRRR-specific workflow. The intended boundary stream uses every 6-hour GFS record (including every second 3-hour record through f120), so WPS and WRF can use a constant 21,600-second boundary interval. The regional GFS subsetting/download pipeline, 384-hour WRF integration, and long-range validation must be implemented and tested before forecasts are considered operational.

Static WPS geography must be generated for the FSCWRF domain; SCWRF's Southern California `geo_em.d01.nc` must not be reused.

## Acknowledgment

FSCWRF reuses selected infrastructure and visualization code from [SCWRF](https://github.com/TemeculaWeatherTeen/SCWRF).