#!/usr/bin/env python3
"""Build the SRW config for the FSCFV3 Southwest 15-km experiment."""
import os
import sys
from pathlib import Path

import yaml

if len(sys.argv) != 4:
    raise SystemExit("usage: make_southwest_config.py YYYYMMDDHH FORECAST_HOURS OUTPUT")

cycle, hours_text, output = sys.argv[1:]
if len(cycle) != 10 or not cycle.isdigit() or cycle[8:10] not in {"00", "06", "12", "18"}:
    raise SystemExit(f"Invalid GFS cycle: {cycle}")
hours = int(hours_text)
if hours not in {6, 12, 24, 48, 72, 168}:
    raise SystemExit(f"Unsupported forecast length: {hours}")

work = os.environ.get("WORK", "/work")
repo = Path(__file__).resolve().parent.parent
config_text = (repo / "config/socal_fv3.yaml").read_text()
config_text = config_text.replace("__CYCLE__", cycle).replace("/work/", work.rstrip("/") + "/")
cfg = yaml.safe_load(config_text)

fix = work + "/case-data/fix/fix"
cfg["user"].update(MACHINE="linux", ACCOUNT="community")
cfg["platform"] = {
    "WORKFLOW_MANAGER": "none",
    "SCHED": "none",
    "NCORES_PER_NODE": 4,
    "RUN_CMD_UTILS": "mpirun --allow-run-as-root --oversubscribe -n 4",
    "RUN_CMD_FCST": "mpirun --allow-run-as-root --oversubscribe -n ${PE_MEMBER01}",
    "RUN_CMD_SERIAL": "env",
    "RUN_CMD_POST": "",
    "EXTRN_MDL_DATA_STORES": "disk",
    "FIXgsm": fix + "/fix_am",
    "FIXaer": fix + "/fix_aer",
    "FIXlut": fix + "/fix_lut",
    "FIXorg": fix + "/fix_orog",
    "FIXsfc": fix + "/fix_sfc_climo",
}
cfg["workflow"].update(
    EXPT_BASEDIR=work + "/expt_dirs",
    EXPT_SUBDIR="southwest",
    EXPTDIR=work + "/expt_dirs/southwest",
    FCST_LEN_HRS=hours,
    PREEXISTING_DIR_METHOD="delete",
    COMPILER="gnu",
    SYMLINK_FIX_FILES=True,
)
cfg["task_run_fcst"]["OMP_NUM_THREADS_RUN_FCST"] = 1
Path(output).write_text(yaml.safe_dump(cfg, sort_keys=False))
