from pathlib import Path
import sys
import xml.etree.ElementTree as ET

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("MXF-Broadcast-QC_MacOS")
out_dir = Path(sys.argv[2]) if len(sys.argv) > 2 else Path("/tmp/qc-workflow-scripts")
out_dir.mkdir(parents=True, exist_ok=True)
workflows = sorted(root.glob("*.workflow"))
if not workflows:
    raise SystemExit(f"Keine Workflows gefunden: {root}")

for workflow in workflows:
    contents = workflow / "Contents"
    for plist in sorted(contents.glob("*.plist")):
        ET.parse(plist)
        print(f"XML OK: {plist}")

    wflow = contents / "document.wflow"
    tree = ET.parse(wflow)
    print(f"XML OK: {wflow}")
    parents = {child: parent for parent in tree.iter() for child in parent}
    scripts = []
    for key in tree.iter("key"):
        if key.text != "COMMAND_STRING":
            continue
        parent = parents[key]
        children = list(parent)
        index = children.index(key)
        if index + 1 < len(children) and children[index + 1].tag == "string" and children[index + 1].text:
            scripts.append(children[index + 1].text)
    if len(scripts) != 1:
        raise SystemExit(f"{wflow}: erwartete einen COMMAND_STRING, gefunden: {len(scripts)}")
    target = out_dir / f"{workflow.name}.zsh"
    target.write_text(scripts[0], encoding="utf-8")
    print(f"Extrahiert: {target}")
