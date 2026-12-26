#!/usr/bin/env python3
"""Plot composite reflectivity from one FV3 phyfHHH.nc file."""
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from netCDF4 import Dataset


def main(source, target):
    with Dataset(source) as ds:
        refl = np.ma.filled(ds["refl_10cm"][0], np.nan).astype(float)
        lat, lon = ds["lat"][:], ds["lon"][:]
    if refl.ndim == 3:
        refl = np.nanmax(refl, axis=0)  # composite over height
    lon = np.where(lon > 180, lon - 360, lon)
    fig, ax = plt.subplots(figsize=(10, 8))
    mesh = ax.pcolormesh(lon, lat, np.ma.masked_less(np.ma.masked_invalid(refl), 5),
                         cmap="turbo", vmin=5, vmax=70, shading="auto")
    fig.colorbar(mesh, ax=ax, label="dBZ", shrink=0.8)
    hour = source.rsplit("phyf", 1)[1].split(".")[0]
    ax.set(title=f"FSCFV3 composite reflectivity, forecast hour {hour}",
           xlabel="Longitude", ylabel="Latitude")
    fig.savefig(target, dpi=120, bbox_inches="tight")
    plt.close(fig)


if __name__ == "__main__":
    main(*sys.argv[1:])
