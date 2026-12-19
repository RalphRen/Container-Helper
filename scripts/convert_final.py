#!/usr/bin/env python3
"""Final conversion: 27 reefers from Excel 装船检查表 (人工核实).
Fields: containerNumber, bay, row, tier, temperature (设定温度), ventilation (开/关/无).
EDI (TMP-based, SGSIN) is used as cross-check only — positions & temps match exactly."""
import json, openpyxl

def pad2(s):
    return str(int(s)).zfill(2)

wb = openpyxl.load_workbook("resources/096S SIN 冷箱温度记录表.xlsx", data_only=True)
ws = wb["装船检查表"]

out = []
for r in range(8, ws.max_row + 1):
    number = ws.cell(row=r, column=2).value   # CNTR NO
    pos = ws.cell(row=r, column=3).value      # PSTN
    set_digital = ws.cell(row=r, column=5).value  # SETTING TEMP Digital
    vent = ws.cell(row=r, column=9).value     # VENT Manifest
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

    vent_cn = None  # 无
    if vent not in (None, ""):
        v = str(vent).strip().lower()
        if v in ("closed", "close", "关"):
            vent_cn = "关"
        elif v in ("open", "开"):
            vent_cn = "开"

    out.append({"containerNumber": number, "bay": bay, "row": row, "tier": tier,
                "temperature": temp, "ventilation": vent_cn})

# 去重（按箱号），保持装船检查表顺序
seen = set()
unique = []
for r in out:
    if r["containerNumber"] in seen:
        continue
    seen.add(r["containerNumber"])
    unique.append(r)

with open("resources/reefers.json", "w", encoding="utf-8") as f:
    json.dump(unique, f, ensure_ascii=False, indent=2)

print("Final reefers:", len(unique))
print("with temperature:", sum(1 for r in unique if r["temperature"] is not None))
print("ventilation distribution:", {v: sum(1 for r in unique if r["ventilation"] == v) for v in ("开", "关", None)})
print("tiers:", sorted({r["tier"] for r in unique}))
print("bays:", sorted({r["bay"] for r in unique}, key=int))
print("\nsample:")
for r in unique[:5]:
    print("  ", r)
