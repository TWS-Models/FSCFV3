# FSCFV3 migration plan

## Forecast target

- Regional model: UFS Short-Range Weather Application, FV3-LAM.
- Forecast length target: 168 hours (7 days).
- Initialization and lateral boundary source: GFS 0.25-degree GRIB2.
- GFS cycles: 00Z, 06Z, 12Z, and 18Z.
- Boundary interval target: 3 hours.
- Domain: custom Southern California / Southwest grid spanning the San Luis Obispo region southward through San Diego and eastward to Yuma, Arizona, with adjacent eastern Pacific waters.
- Delivery targets to preserve: `live` branch, GitHub Pages, forecast-hour imagery, and map tiles.

## Custom Southern California grid

The initial custom grid definition is in `config/socal_fv3.yaml`. It uses the SRW v3.0.0 ESGgrid method, which invokes UFS_UTILS regional grid generation:

| Parameter | Value |
|---|---:|
| Projection for output products | Lambert conformal |
| Grid center | 33.6°N, 117.4°W |
| Native FV3-LAM grid | 200 × 180 cells |
| Nominal grid spacing | 4.2 km |
| Native grid halo | 6 cells |
| Physics suite | FV3_HRRR (convection-permitting configuration) |
| Model time step target | 30 seconds |
| Output grid | 194 × 174 at 4.2 km |
| Output lower-left | 30.25129178°N, 121.60533845°W |

The output grid bounds are approximately 30.25–36.79°N and 121.94–112.86°W. This provides coverage from the San Luis Obispo area to Yuma and includes Southern California, the Mojave/Colorado deserts, and a substantial Pacific marine sector. The 4.2-km configuration is an experimental compromise between regional coverage and convection-permitting detail; the SRW v3.0.0 documentation does not list this exact custom grid/physics pairing as a supported operational configuration.

The YAML contains `__CYCLE__` placeholders. The forecast launcher must replace both with the selected GFS cycle before passing the file to SRW. The GFS staging directory must contain f000 and every 3-hourly boundary through the selected forecast length.

## Important architecture

FSCFV3 is not a global GFS rerun. GFS provides the regional model's initial state and time-varying lateral boundary conditions. FV3-LAM integrates the atmosphere inside the regional grid. A 168-hour regional forecast is an experimental extension: validate long integrations, boundary availability, restart behavior, and numerical stability before enabling scheduled production runs.

The SRW preprocessing utility `chgres_cube` converts raw GRIB2 external-model input into FV3-compatible initial and lateral-boundary NetCDF files. WRF's `ungrib`, `metgrid`, `real.exe`, and `wrf.exe` sequence is not reusable as the FV3 preprocessing/model execution path.

## Pinned upstream baseline

Use the public SRW application release tag `ufs-srw-v3.0.0` as the initial integration baseline, not the moving `develop` branch.

The release's `Externals.cfg` pins:
- UFS_UTILS: `0efd4ee`
- ufs-weather-model: `release/public-v3.0.0`
- UPP: `ce5f3b1`
- NEXUS: `e153072`
- AQM-utils: `e236acd`

These pins are a starting point, not proof that a generic GitHub-hosted runner can build or execute the complete stack.

## Migration phases

1. Reproduce the official SRW short test case and verify FV3-LAM output.
2. Generate and validate the custom Southern California ESG grid and its static/orography/surface-climatology data.
3. Adapt the GFS downloader/staging to the SRW input directory and filename conventions.
4. Validate the custom grid with short 6- and 24-hour forecasts.
5. Validate 48-hour integration, restart/checkpoint behavior, and lateral boundaries.
6. Test 168-hour integration and compare against GFS while monitoring forecast drift.
7. Replace WRF-specific plotting with FV3/UPP product readers.
8. Reconnect live progress publishing and GitHub Pages only after the model run is reliable.
9. Remove WRF-specific code from the active forecast path after FV3 production validation.

## Current status

The custom Southern California grid configuration has been added, but it has not yet been generated or run. The production workflow and Dockerfile still execute WRF/WPS; they must be replaced before main can honestly be described as an FV3-only forecast pipeline.

## Build-environment constraint

SRW v3.0.0 requires a large scientific software stack and substantial fixed-data storage. The GitHub-hosted runner smoke test is an integration experiment, not a production compute environment. The documented GNU software-stack image is `noaaepic/rocky9-gcc13.3.1-spack-stack:v1.9.2-ufs-wm-srw`.
