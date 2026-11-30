"""Check ADR 0004 without generating an Xcode project or resolving packages."""

import json
from pathlib import Path
import re
import subprocess
import sys


UI_MODULES = {"SwiftUI", "UIKit", "AppKit", "WatchKit", "Charts"}
IMPORT = re.compile(
    r"\bimport\s+(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?"
    r"([A-Za-z_][A-Za-z_0-9]*)"
)
# Ignore ordinary Swift comments and strings, retaining line numbers for diagnostics.
NON_CODE = re.compile(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"', re.DOTALL)


def imports(source):
    code = NON_CODE.sub(lambda match: re.sub(r"[^\n]", " ", match[0]), source)
    return [(match[1], code.count("\n", 0, match.start()) + 1)
            for match in IMPORT.finditer(code)]


def check(root, project, package):
    errors = []
    apps = {name: target for name, target in project["targets"].items()
            if target["type"] == "application"}
    if not {"BetterFitApp", "BetterFitWatch"} <= apps.keys():
        errors.append("Apps/iOS/project.yml: expected both iOS and watchOS app targets")
    for name, target in sorted(apps.items()):
        dependencies = target.get("dependencies", [])
        # XcodeGen defaults an omitted product to the package name.
        allowed = ({"package": "BetterFit"}, {"package": "BetterFit", "product": "BetterFit"})
        if len(dependencies) != 1 or dependencies[0] not in allowed:
            errors.append(f"Apps/iOS/project.yml: {name} must depend only on the BetterFit product")

    commands = {target["name"] for target in package["targets"]
                if target["type"] == "executable"}
    commands.update(target for product in package["products"]
                    if "executable" in product["type"] for target in product["targets"])
    for directory, forbidden in [("Apps/iOS", commands), ("Sources/BetterFit", UI_MODULES)]:
        sources = sorted((root / directory).rglob("*.swift"))
        if not sources:
            errors.append(f"{directory}: expected Swift sources")
        for path in sources:
            for module, line in imports(path.read_text()):
                if module in forbidden:
                    errors.append(f"{path.relative_to(root)}:{line}: forbidden import {module}")
    return errors


def main():
    root = Path(__file__).resolve().parents[1]
    try:
        project = json.loads(subprocess.check_output([
            "xcodegen", "dump", "--spec", "Apps/iOS/project.yml", "--type", "json", "--no-env"
        ], cwd=root, text=True))
        package = json.loads(subprocess.check_output(
            ["swift", "package", "dump-package"], cwd=root, text=True))
        errors = check(root, project, package)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"Package boundary check could not run: {error}", file=sys.stderr)
        return 1
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("Package boundaries passed (app products, command imports, library UI imports).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
