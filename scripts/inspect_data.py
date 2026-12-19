#!/usr/bin/env python3
"""Inspect the two data sources: EDI manifest + Excel loading-check sheet."""
import sys, os, json

# --- EDI parsing ---
EDI = "resources/2E_COSCOISTANB096S_MDG_VGM.edi"

def parse_edi(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        content = f.read()
    segments = content.split("'")
    containers = []
    current = None
    for seg in segments:
        seg = seg.strip()
        if seg.startswith("EQD+CN+"):
            if current is not None:
                containers.append(current)
            current = []
        if current is not None:
            current.append(seg)
    if current is not None:
        containers.append(current)

    rows = []
    for segs in containers:
        eqd = next((s for s in segs if s.startswith("EQD+CN+")), "")
        ep = eqd.split("+")
        number = ep[2] if len(ep) > 2 else ""
        iso = ep[3] if len(ep) > 3 else ""
        loc = next((s for s in segs if s.startswith("LOC+147+")), "")
        lp = loc.split("+")
        position = lp[2].split(":")[0] if len(lp) > 2 else ""
        tmp = next((s for s in segs if s.startswith("TMP+2+")), "")
        temp = None
        if tmp:
            tp = tmp.split("+")
            if len(tp) > 2:
                temp = tp[2].split(":")[0]
        vgm = next((s for s in segs if s.startswith("MEA+VGM")), "")
        rows.append({"number": number, "iso": iso, "position": position, "temp": temp, "vgm": vgm})
    return rows

edi_rows = parse_edi(EDI)
print("=== EDI ===")
print("total containers:", len(edi_rows))
reefers = [r for r in edi_rows if r["temp"] is not None or "R" in r["iso"]]
print("reefer candidates (temp or R in iso):", len(reefers))
with_tmp = [r for r in edi_rows if r["temp"] is not None]
print("with TMP segment:", len(with_tmp))
# ISO type distribution
from collections import Counter
iso_counts = Counter(r["iso"] for r in edi_rows)
print("ISO type distribution:", dict(iso_counts))
# position length distribution
pos_lens = Counter(len(r["position"]) for r in edi_rows)
print("position length distribution:", dict(pos_lens))
print("\nFirst 12 reefer candidates:")
for r in reefers[:12]:
    print("  ", r)

# --- Excel inspection ---
XLSX = "resources/096S SIN 冷箱温度记录表.xlsx"
try:
    import openpyxl
    wb = openpyxl.load_workbook(XLSX, data_only=False, read_only=True)
    print("\n=== Excel sheet names ===")
    for ws in wb.worksheets:
        print(f"  {ws.title!r}  dims={ws.dimensions}  max_row={ws.max_row} max_col={ws.max_column}")
except Exception as e:
    print("Excel load error:", e)
