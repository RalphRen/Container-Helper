#!/usr/bin/env python3
"""Inspect Excel loading-check sheet + cross-tabulate EDI reefer identification."""
import openpyxl
from collections import Counter, defaultdict

XLSX = "resources/096S SIN 冷箱温度记录表.xlsx"
wb = openpyxl.load_workbook(XLSX, data_only=True)
print("=== Excel sheets ===")
for ws in wb.worksheets:
    print(f"  {ws.title!r}  rows={ws.max_row} cols={ws.max_column}")

for name in wb.sheetnames:
    ws = wb[name]
    if "装船检查" in name or "检查" in name or "温度" in name or "冷箱" in name:
        print(f"\n=== Sheet {name!r} ===")
        for i, row in enumerate(ws.iter_rows(values_only=True)):
            # print first 25 rows
            vals = [("" if v is None else str(v)) for v in row]
            # trim long
            vals = [v[:18] for v in vals]
            print(f"  R{i+1}: {vals}")
            if i >= 24:
                break
