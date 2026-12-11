#!/usr/bin/env python3
"""Convert a CANedge MF4 log to candump -L text (extended-ID classic CAN only).

Requires: pip install asammdf.  Usage: mf4_to_candump.py in.mf4 out.log [--max N] [--skip N]
Only the data frames of the first CAN channel group are read.  No decoding is done here.
"""
import argparse
from asammdf import MDF

ap = argparse.ArgumentParser()
ap.add_argument("src"); ap.add_argument("dst")
ap.add_argument("--max", type=int, default=0, help="stop after N frames written (0 = all)")
ap.add_argument("--skip", type=int, default=0, help="skip first N data frames")
a = ap.parse_args()

mdf = MDF(a.src)
n = 0
with open(a.dst, "w") as out:
    g = next(i for i, grp in enumerate(mdf.groups)
             if any(c.name == "CAN_DataFrame.ID" for c in grp.channels))
    names = ["CAN_DataFrame.BusChannel", "CAN_DataFrame.ID", "CAN_DataFrame.IDE",
             "CAN_DataFrame.DataLength", "CAN_DataFrame.DataBytes"]
    cols = {nm: mdf.get(nm, group=g) for nm in names}
    ts = cols["CAN_DataFrame.ID"].timestamps
    ch, ids, ide, dl, db = (cols[nm].samples for nm in names)
    base = ts[0] if len(ts) else 0.0
    for i in range(a.skip, len(ts)):
        if not int(ide[i]):
            continue  # 11-bit frames are not J1939
        length = int(dl[i])
        data = bytes(db[i][:length]).hex().upper()
        out.write(f"({ts[i]-base:.6f}) can{int(ch[i])} {int(ids[i]) & 0x1FFFFFFF:08X}#{data}\n")
        n += 1
        if a.max and n >= a.max:
            break
print(f"wrote {n} frames")
