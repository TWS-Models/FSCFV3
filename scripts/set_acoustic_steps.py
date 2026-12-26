#!/usr/bin/env python3
"""Set k_split/n_split for FV3_GFS_v16 in SRW's parm/FV3.input.yml.

SRW's defaults (6 and 6) give 36 acoustic steps per dt_atmos, far more than a
15-km grid needs. 2 x 6 at dt_atmos=200 s is a ~17-s acoustic step.
"""
import re
import sys

path = sys.argv[1]
head, sep, tail = open(path).read().partition("\nFV3_GFS_v16:")
assert sep, "FV3_GFS_v16 section not found"
for name, value in (("k_split", 2), ("n_split", 6)):
    tail, count = re.subn(rf"^(    {name}:) 6$", rf"\g<1> {value}", tail, count=1, flags=re.M)
    assert count == 1, f"{name} not found"
open(path, "w").write(head + sep + tail)
