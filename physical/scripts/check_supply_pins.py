import os
import re
from pathlib import Path

netlist = Path(os.environ["DMA_PNR_NETLIST"]).read_text()

lef = Path(os.environ["DMA_CELL_LEF"]).read_text(
    errors="replace"
)

tokens = set(re.findall(
    r"[A-Za-z_][A-Za-z0-9_$]*",
    netlist
))

macro = None
pin = None

supplies = set()
used_cells = set()

for line in lef.splitlines():

    parts = line.split()

    if not parts:
        continue

    if parts[0] == "MACRO" and len(parts) > 1:

        macro = parts[1]
        pin = None

        if macro in tokens:
            used_cells.add(macro)

    elif parts[0] == "PIN" and len(parts) > 1:

        pin = parts[1]

    elif (
        parts[0] == "USE"
        and len(parts) > 1
        and parts[1] in ("POWER", "GROUND")
        and macro in tokens
        and pin is not None
    ):

        supplies.add((pin, parts[1]))

print("Mapped cell types:", len(used_cells))

for supply in sorted(supplies):
    print(*supply)

expected = {
    ("VDD", "POWER"),
    ("VSS", "GROUND")
}

if not used_cells or supplies != expected:

    raise SystemExit(
        "STOP: Review additional supply requirements"
    )

print("STANDARD VDD/VSS SUPPLY CHECK PASSED")
