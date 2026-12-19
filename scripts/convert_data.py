#!/usr/bin/env python3
"""Convert EDI (whole-ship reefers) and Excel 装船检查表 (loading check) to the app's reefers.json format."""
import json, openpyxl
from collections import Counter

def pad2(s):
    return str(int(s)).zfill(2)

def parse_edi_reefers(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        content = f.read()
    segs = content.split("'")
    blocks, cur = [], None
    for s in segs:
        s = s.strip()
        if s.startswith("EQD+CN+"):
            if cur is not None:
                blocks.append(cur)
            cur = []
        if cur is not None:
            cur.append(s)
    if cur is not None:
        blocks.append(cur)

    out = []
    for blk in blocks:
        eqd = next((s for s in blk if s.startswith("EQD+CN+")), "")
        ep = eqd.split("+")
        number = ep[2] if len(ep) > 2 else ""
        iso = ep[3] if len(ep) > 3 else ""
        if "R" not in iso:
            continue  # only reefers
        loc = next((s for s in blk if s.startswith("LOC+147+")), "")
        lp = loc.split("+")
        pos = lp[2].split(":")[0] if len(lp) > 2 else ""
        if len(pos) < 7:
            continue
        bay = pad2(pos[:3])
        row = pos[3:5]
        tier = pos[5:7]
        tmp = next((s for s in blk if s.startswith("TMP+2+")), "")
        temp = None
        if tmp:
            tp = tmp.split("+")
            if len(tp) > 2:
                raw = tp[2].split(":")[0]
                try:
                    temp = float(raw)
                except ValueError:
                    temp = None
        out.append({"containerNumber": number, "bay": bay, "row": row, "tier": tier,
                    "temperature": temp})
    return out

def parse_excel_check(path):
    wb = openpyxl.load_workbook(path, data_only=True)
    ws = wb["装船检查表"]
    out = []
    for r in range(8, ws.max_row + 1):
        number = ws.cell(row=r, column=2).value
        pos = ws.cell(row=r, column=3).value
        set_digital = ws.cell(row=r, column=5).value  # SETTING TEMP Digital
        vent = ws.cell(row=r, column=9).value          # VENT Manifest
        if number is None and pos is None:
            continue
        number = str(number).strip() if number is not None else ""
        pos = str(pos).strip() if pos is not None else ""
        if not number or len(pos) < 6:
            continue
        bay = pad2(pos[:2])
        row = pos[2:4]
        tier = pos[4:6]
        temp = None
        if set_digital not in (None, "", "√", "/"):
            try:
                temp = float(str(set_digital).strip())
            except ValueError:
                temp = None
        vent_cn = None
        if vent not in (None, ""):
            v = str(vent).strip().lower()
            if v in ("closed", "close", "关"):
                vent_cn = "关"
            elif v in ("open", "开"):
                vent_cn = "开"
        out.append({"containerNumber": number, "bay": bay, "row": row, "tier": tier,
                    "temperature": temp, "ventilation": vent_cn})
    return out

edi = parse_edi_reefers("resources/2E_COSCOISTANB096S_MDG_VGM.edi")
xls = parse_excel_check("resources/096S SIN 冷箱温度记录表.xlsx")

print("EDI reefers:", len(edi))
print("Excel 装船检查表 reefers:", len(xls))

# cross-check
edi_nums = {r["containerNumber"] for r in edi}
xls_nums = {r["containerNumber"] for r in xls}
print("Excel box numbers found in EDI reefers:", len(xls_nums & edi_nums), "/", len(xls_nums))
missing = xls_nums - edi_nums
if missing:
    print("  (not in EDI R-list):", sorted(missing))

# bay/tier stats
edi_bays = sorted({r["bay"] for r in edi}, key=int)
xls_bays = sorted({r["bay"] for r in xls}, key=int)
print("\nEDI bays:", edi_bays)
print("Excel bays:", xls_bays)
print("tiers (union):", sorted({r["tier"] for r in edi + xls}, key=int))
print("rows (union):", sorted({r["row"] for r in edi + xls}, key=int))

# write outputs
def write_json(obj, path):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
    print("wrote", path, "->", len(obj), "containers")

write_json(xls, "resources/reefers_loading_check.json")
write_json(edi, "resources/reefers_full_ship.json")

print("\n=== 装船检查表 sample (first 5) ===")
for r in xls[:5]:
    print("  ", r)
print("\n=== EDI full-ship sample (first 5) ===")
for r in edi[:5]:
    print("  ", r)
