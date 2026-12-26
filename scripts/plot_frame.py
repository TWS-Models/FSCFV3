#!/usr/bin/env python3
"""Plot composite reflectivity from one FV3 phyfHHH.nc file."""
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from netCDF4 import Dataset


def lambert(lat, lon, lat0=32.8, lon0=-121.5):
    """Lambert conformal x, y in km, matching the output grid in socal_fv3.yaml."""
    p0 = np.radians(lat0)
    n = np.sin(p0)
    f = np.cos(p0) * np.tan(np.pi / 4 + p0 / 2) ** n / n
    rho0 = 6371.2 * f / np.tan(np.pi / 4 + p0 / 2) ** n
    rho = 6371.2 * f / np.tan(np.pi / 4 + np.radians(lat) / 2) ** n
    theta = n * np.radians(lon - lon0)
    return rho * np.sin(theta), rho0 - rho * np.cos(theta)


def main(source, target):
    with Dataset(source) as ds:
        refl = np.ma.filled(ds["refl_10cm"][0], np.nan).astype(float)
        lat, lon = ds["lat"][:], ds["lon"][:]
    if refl.ndim == 3:
        refl = np.nanmax(refl, axis=0)  # composite over height
    lon = np.where(lon > 180, lon - 360, lon)
    fig, ax = plt.subplots(figsize=(10, 8))
    x, y = lambert(np.asarray(lat), np.asarray(lon))
    mesh = ax.pcolormesh(x, y, np.ma.masked_less(np.ma.masked_invalid(refl), 5),
                         cmap="turbo", vmin=5, vmax=70, shading="auto")
    fig.colorbar(mesh, ax=ax, label="dBZ", shrink=0.8)
    hour = source.rsplit("phyf", 1)[1].split(".")[0]
    ax.set(title=f"FSCFV3 composite reflectivity, forecast hour {hour}",
           xlabel="km east of 121.5W", ylabel="km north of 32.8N")
    ax.set_aspect("equal")
    fig.savefig(target, dpi=120, bbox_inches="tight")
    plt.close(fig)


if __name__ == "__main__":
    main(*sys.argv[1:])
