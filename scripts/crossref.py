#!/usr/bin/env python3
"""Cross-reference Excel 装船检查表 positions vs EDI LOC+147, and list EDI reefers by POL."""
import openpyxl

# --- parse EDI (all containers, with POL/POD) ---
def parse_edi(path):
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
    rows = {}
    for blk in blocks:
        eqd = next((s for s in blk if s.startswith("EQD+CN+")), "")
        ep = eqd.split("+")
        num = ep[2] if len(ep) > 2 else ""
        iso = ep[3] if len(ep) > 3 else ""
        if "R" not in iso:
            continue
        loc147 = next((s for s in blk if s.startswith("LOC+147+")), "")
        lp = loc147.split("+")
        pos = lp[2].split(":")[0] if len(lp) > 2 else ""
        pol = next((s for s in blk if s.startswith("LOC+9+")), "").split("+")
        pol = pol[2].split(":")[0] if len(pol) > 2 else ""
        pod = next((s for s in blk if s.startswith("LOC+11+")), "").split("+")
        pod = pod[2].split(":")[0] if len(pod) > 2 else ""
        rows[num] = {"iso": iso, "pos": pos, "pol": pol, "pod": pod}
    return rows

edi = parse_edi("resources/2E_COSCOISTANB096S_MDG_VGM.edi")
print("EDI reefers total:", len(edi))

from collections import Counter
print("EDI reefers by POL:", dict(Counter(r['pol'] for r in edi.values())))

# --- Excel 装船检查表 ---
wb = openpyxl.load_workbook("resources/096S SIN 冷箱温度记录表.xlsx", data_only=True)
ws = wb["装船检查表"]
xls = []
for r in range(8, ws.max_row + 1):
    num = ws.cell(row=r, column=2).value
    pos = ws.cell(row=r, column=3).value
    if num is None and pos is None:
        continue
    num = str(num).strip() if num is not None else ""
    pos = str(pos).strip() if pos is not None else ""
    if num and len(pos) >= 6:
        xls.append((num, pos))

print("\n=== Cross-reference (Excel vs EDI) ===")
print(f"{'Box':<12} {'ExcelPSTN':<8} {'Excel b/r/t':<12} {'EDI pos':<9} {'EDI b/r/t':<12} {'POL':<6}")
for num, pos in xls:
    eb, er, et = pos[:2], pos[2:4], pos[4:6]
    r = edi.get(num)
    if r is None:
        print(f"{num:<12} {pos:<8} {eb}/{er}/{et:<12} {'MISSING':<9}")
        continue
    raw = r['pos']
    if len(raw) >= 7:
        rb, rr, rt = raw[:3], raw[3:5], raw[5:7]
    else:
        rb, rr, rt = raw[:2], raw[2:4], raw[4:6]
    print(f"{num:<12} {pos:<8} {eb}/{er}/{et:<12} {raw:<9} {rb}/{rr}/{rt:<12} {r['pol']:<6}")
