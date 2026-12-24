# FSCFV3 migration plan

## Forecast target

- Regional model: UFS Short-Range Weather Application, FV3-LAM.
- Forecast length: 168 hours (7 days).
- Initialization and lateral boundary source: GFS 0.25-degree GRIB2.
- GFS cycles: 00Z, 06Z, 12Z, and 18Z.
- Boundary interval: 3 hours, f000 through f168.
- Domain: Southwest United States with adjacent eastern Pacific waters.
- Existing delivery targets to preserve: `live` branch, GitHub Pages, forecast-hour imagery, and map tiles.

## Important architecture

FSCFV3 is not a global GFS rerun. GFS provides the regional model's initial state and time-varying lateral boundary conditions. FV3-LAM integrates the atmosphere inside the regional grid. A 168-hour regional forecast is an experimental extension: SRW v3.0.0 documents the configurable `FCST_LEN_HRS` and `LBC_SPEC_INTVL_HRS` settings, but its standard application is intended for short-range forecasts. We must validate long integrations, restart behavior, boundary availability, and numerical stability before enabling scheduled production runs.

The SRW preprocessing utility `chgres_cube` converts raw GRIB2 external-model input into FV3-compatible initial and lateral-boundary NetCDF files. WRF's `ungrib`, `metgrid`, `real.exe`, and `wrf.exe` sequence is not reusable as the FV3 preprocessing/model execution path.

## Pinned upstream baseline

Use the public SRW application release tag `ufs-srw-v3.0.0` as the initial integration baseline, not the moving `develop` branch.

The release's `Externals.cfg` pins:
- UFS_UTILS: `0efd4ee`
- ufs-weather-model: `release/public-v3.0.0`
- UPP: `ce5f3b1`
- NEXUS: `e153072`
- AQM-utils: `e236acd`

These pins are a starting point, not proof that a generic GitHub-hosted runner can build or execute the complete stack. First reproduce the official build/test case on a supported Linux environment, then assess runner memory, disk, CPU, MPI, and wall-time constraints.

## Migration phases

1. Build a reproducible container or build environment for the pinned release.
2. Run the upstream short test case and verify FV3-LAM output.
3. Configure the Southwest regional grid and static grid/orography/surface climatology data.
4. Adapt the existing regional GFS downloader/staging to the SRW input directory and filename conventions.
5. Validate 6-, 24-, and 48-hour forecasts before attempting 168 hours.
6. Test 168-hour integration and restart/checkpoint behavior; compare against GFS and monitor drift.
7. Replace WRF-specific plotting with FV3/UPP product readers.
8. Reconnect the existing live progress publishing and GitHub Pages deployment only after the model run is reliable.

## Current status

This branch is a migration workspace. The current workflow and Dockerfile still execute WRF/WPS and must not be described as an operational FV3 forecast. The existing `main` branch is intentionally left untouched.

## Build-environment constraint discovered

The v3.0.0 user guide lists more than 90 GB of disk space for a standard short test setup, including the software stack, source, fixed datasets, boundary data, and model output. The official GNU container workflow uses a Rocky Linux 9 / GCC 13.3.1 / OpenMPI software-stack image and Apptainer/Singularity, then builds SRW with `devbuild.sh`. It is not a small Ubuntu/GFortran Docker build like the former WRF image.

Therefore, the first GitHub Actions job added here is deliberately a lightweight provenance check: it verifies the SRW release tag and the exact external dependency pins. It does **not** claim to compile or run FV3. A real model build/run needs a suitably provisioned Linux host or runner with the compatible container runtime, MPI environment, and substantial disk space. We should not spend Actions minutes attempting a build on an undersized standard runner.

The SRW v3.0.0 guide's documented GNU software-stack image is:
`noaaepic/rocky9-gcc13.3.1-spack-stack:v1.9.2-ufs-wm-srw`.
The guide's recommended container workflow is Apptainer/Singularity, with the model source and runtime datasets mounted into the container.
