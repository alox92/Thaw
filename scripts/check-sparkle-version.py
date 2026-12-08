#!/usr/bin/env python3
"""Fail when a release workflow's Sparkle version differs from the pinned one.

Each release workflow passes `sparkle-version` to org-ci by hand. The app it
releases links the Sparkle version in its Xcode project's Package.resolved, so
the two must name the same release. Punkto's package keeps a Package.resolved
of its own, which its workflow names, so that one is checked too.
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAIRS = [
    (".github/workflows/release.yml", "Thaw.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"),
    (".github/workflows/release-punkto.yml", "packages/Punkto/App/Punkto.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"),
    (".github/workflows/release-punkto.yml", "packages/Punkto/Package.resolved"),
]


def workflow_version(path):
    match = re.search(r'^\s*sparkle-version:\s*"?([^"\s]+)"?\s*$', (ROOT / path).read_text(), re.MULTILINE)
    return match.group(1) if match else None


def resolved_version(path):
    pins = json.loads((ROOT / path).read_text())["pins"]
    return next((pin["state"].get("version") for pin in pins if pin["identity"] == "sparkle"), None)


def main():
    failed = False
    for workflow, resolved in PAIRS:
        passed, pinned = workflow_version(workflow), resolved_version(resolved)
        if passed is None or passed != pinned:
            print(f"error: {workflow} passes sparkle-version {passed}, but {resolved} pins Sparkle {pinned}.", file=sys.stderr)
            failed = True
        else:
            print(f"{workflow} matches {resolved} (Sparkle {pinned}).")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
