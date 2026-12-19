#!/usr/bin/env python3
"""Deep analysis: Excel 装船检查表 columns + EDI reefer cross-tab."""
import openpyxl
from collections import Counter

XLSX = "resources/096S SIN 冷箱温度记录表.xlsx"
wb = openpyxl.load_workbook(XLSX, data_only=True)
ws = wb["装船检查表"]

print("=== 装船检查表 data rows (from row 8) ===")
data_rows = []
for r in range(8, ws.max_row + 1):
    vals = [ws.cell(row=r, column=c).value for c in range(1, 14)]
    if vals[1] is None and vals[2] is None:
        continue
    data_rows.append(vals)

print("data rows:", len(data_rows))

def col(i):
    return Counter(str(v).strip() if v is not None else "" for v in [r[i] for r in data_rows])

print("\nCol B (CNTR NO) sample:", [r[1] for r in data_rows[:5]])
print("Col C (PSTN) sample:", [r[2] for r in data_rows[:5]])
print("\nCol E (SETTING Digital) non-empty count:", sum(1 for r in data_rows if r[4] not in (None, "")))
print("Col E distinct:", dict(col(4)))
print("\nCol F (SETTING Chart) non-empty:", sum(1 for r in data_rows if r[5] not in (None, "")))
print("\nCol G (PRESENT Digital) non-empty:", sum(1 for r in data_rows if r[6] not in (None, "")))
print("Col G distinct:", dict(col(6)))
print("\nCol H (PRESENT Chart) non-empty:", sum(1 for r in data_rows if r[7] not in (None, "")))
print("\nCol I (VENT Manifest) distinct:", dict(col(8)))
print("\nCol J (VENT Actual Cbm/H) non-empty:", sum(1 for r in data_rows if r[9] not in (None, "")))
print("Col J distinct:", dict(col(9)))
print("\nCol K (SEAL) non-empty:", sum(1 for r in data_rows if r[10] not in (None, "")))
print("Col L (LOAD'G TIME) non-empty:", sum(1 for r in data_rows if r[11] not in (None, "")))
print("Col M (CONDITN) distinct:", dict(col(12)))

print("\nFirst 8 full data rows:")
for r in data_rows[:8]:
    print("  ", [str(v)[:12] if v is not None else "" for v in r])

# position length / bay extraction
print("\nPSTN lengths:", dict(Counter(len(str(r[2]).strip()) for r in data_rows if r[2])))

# --- EDI reefer cross-tab ---
print("\n\n=== EDI cross-tab ===")
EDI = "resources/2E_COSCOISTANB096S_MDG_VGM.edi"
with open(EDI, encoding="utf-8", errors="replace") as f:
    content = f.read()
segs = content.split("'")
containers = []
cur = None
for s in segs:
    s = s.strip()
    if s.startswith("EQD+CN+"):
        if cur is not None:
            containers.append(cur)
        cur = []
    if cur is not None:
        cur.append(s)
if cur is not None:
    containers.append(cur)

rows = []
for seglist in containers:
    eqd = next((s for s in seglist if s.startswith("EQD+CN+")), "")
    ep = eqd.split("+")
    number = ep[2] if len(ep) > 2 else ""
    iso = ep[3] if len(ep) > 3 else ""
    loc = next((s for s in seglist if s.startswith("LOC+147+")), "")
    lp = loc.split("+")
    pos = lp[2].split(":")[0] if len(lp) > 2 else ""
    tmp = next((s for s in seglist if s.startswith("TMP+2+")), "")
    temp = None
    if tmp:
        tp = tmp.split("+")
        if len(tp) > 2:
            temp = tp[2].split(":")[0]
    rows.append({"number": number, "iso": iso, "pos": pos, "temp": temp})

isR = lambda iso: "R" in iso
r_iso = [r for r in rows if isR(r["iso"])]
tmp_only = [r for r in rows if r["temp"] is not None and not isR(r["iso"])]
r_and_tmp = [r for r in rows if isR(r["iso"]) and r["temp"] is not None]
r_no_tmp = [r for r in rows if isR(r["iso"]) and r["temp"] is None]

print("total:", len(rows))
print("ISO含R:", len(r_iso))
print("  R且TMP:", len(r_and_tmp), " R无TMP:", len(r_no_tmp))
print("非R但有TMP:", len(tmp_only))
print("非R但有TMP的ISO分布:", dict(Counter(r['iso'] for r in tmp_only)))
print("\n非R但有TMP 样例:")
for r in tmp_only[:10]:
    print("  ", r)
