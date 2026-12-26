#!/usr/bin/env python3
"""Writes the licences of everything inside the app: Scripts/notices.py CHECKOUTS FILE

CHECKOUTS is .build/checkouts of a build on a Mac. Every package there counts,
because a package without a licence file must not go unnoticed."""
import pathlib, sys

checkouts, target = map(pathlib.Path, sys.argv[1:])
packages = sorted((p for p in checkouts.iterdir() if p.is_dir()), key=lambda p: p.name.lower())
if "CirclePost-SDK" not in [p.name for p in packages]:
    sys.exit(f"{checkouts} is not from a build on a Mac")
parts = ["CirclePost Playground contains these packages. Their licences follow.\n\n" + "\n".join(p.name for p in packages)]
for package in packages:
    files = [f for f in sorted(package.iterdir()) if f.is_file()
             and f.name.upper().split(".")[0].replace("_", "-") in ("LICENSE", "NOTICE", "THIRD-PARTY-NOTICES")]
    if not any(f.name.upper().startswith("LICENSE") for f in files):
        sys.exit(f"{package.name} has no licence file")
    files += sorted(f for f in package.glob("Licenses/**/*") if f.is_file())
    if package.name == "CirclePost-SDK":
        files.append(package / "rust/circlepost-ffi/THIRD-PARTY-NOTICES.txt")  # the crates of the Rust core
    for file in files:
        parts.append(f"{'=' * 72}\n{package.name}: {file.relative_to(package)}\n{'=' * 72}\n\n" + file.read_text(encoding="utf-8").strip())
target.write_text("\n\n\n".join(parts) + "\n", encoding="utf-8")
print(f"{len(packages)} packages in {target}")
