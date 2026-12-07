#!/usr/bin/env python3
"""Operate on an explicitly selected BetterFit iOS draft and build."""

import argparse
import json
from pathlib import Path
import subprocess

from testflight_archive import BUNDLE_ID, validate_versions


ACTIONS = ("status", "upload-and-attach", "attach", "submit", "release")
EDITABLE_STATES = {
    "PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED",
    "METADATA_REJECTED", "REJECTED", "INVALID_BINARY",
}
RELEASE_STARTED_STATES = {
    "PROCESSING_FOR_APP_STORE", "PROCESSING_FOR_DISTRIBUTION", "PENDING_APPLE_RELEASE",
    "READY_FOR_DISTRIBUTION", "READY_FOR_SALE",
}


def asc(*args):
    # Tool diagnostics can contain derived tokens or signed upload URLs.
    output = subprocess.run(
        ["asc", *args, "--output", "json"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, check=True,
    ).stdout
    return json.loads(output) if output.strip() else {}


def find_version(version):
    versions = asc(
        "versions", "list", "--app", BUNDLE_ID, "--platform", "IOS",
        "--version", version, "--include", "build", "--limit", "2",
    )["data"]
    if len(versions) != 1 or versions[0]["attributes"]["versionString"] != version:
        raise ValueError(f"Expected one BetterFit iOS version {version}. Create the draft in App Store Connect first.")
    return versions[0]


def find_build(version, number):
    builds = asc(
        "builds", "list", "--app", BUNDLE_ID, "--platform", "IOS",
        "--version", version, "--build-number", number, "--processing-state", "all", "--limit", "2",
    )["data"]
    if len(builds) > 1:
        raise ValueError(f"App Store Connect returned multiple matches for {version} ({number}).")
    return builds[0] if builds else None


def attached_build(version):
    return (version.get("relationships", {}).get("build", {}).get("data") or {}).get("id")


def run(action, version, number, ipa=None):
    validate_versions(version, number)
    version_record = find_version(version)
    attributes = version_record["attributes"]
    state = attributes.get("appVersionState") or attributes["appStoreState"]
    version_id = version_record["id"]
    build = find_build(version, number)
    selection = f"BetterFit iOS {version} ({number})"
    print(f"{selection} is targeting App Store version state {state}.", flush=True)

    if action == "status":
        if build is None:
            print("The requested build is not present in App Store Connect.")
        else:
            print(f"Build state is {build['attributes']['processingState']}. "
                  f"Attached to this version: {attached_build(version_record) == build['id']}.")
        return

    if build and build["attributes"].get("buildAudienceType") == "INTERNAL_ONLY":
        raise ValueError(f"{selection} was uploaded for internal TestFlight only.")

    if action in {"upload-and-attach", "attach"}:
        if build and attached_build(version_record) == build["id"]:
            print(f"{selection} is already attached.")
            return
        if state not in EDITABLE_STATES:
            raise ValueError(f"Cannot attach a build while {version} is {state}.")
        if action == "upload-and-attach" and build is None:
            if ipa is None or not ipa.is_file():
                raise ValueError("A signed IPA is required for upload-and-attach.")
            asc(
                "builds", "upload", "--app", BUNDLE_ID, "--ipa", str(ipa), "--platform", "IOS",
                "--version", version, "--build-number", number, "--if-exists", "skip",
            )
        asc(
            "versions", "attach-build", "--version-id", version_id,
            "--build-number", number, "--wait", "--timeout", "20m",
        )
        build = find_build(version, number)
        if build is None or attached_build(find_version(version)) != build["id"]:
            raise ValueError(f"Could not verify the attachment for {selection}. Rerun attach to reconcile.")
        print(f"Attached {selection}.")
        return

    if build is None or attached_build(version_record) != build["id"]:
        raise ValueError(f"Attach {selection} before running {action}.")

    if action == "submit":
        if state in {"WAITING_FOR_REVIEW", "IN_REVIEW"}:
            print(f"{selection} is already in App Review.")
            return
        if state not in EDITABLE_STATES or attributes.get("releaseType") != "MANUAL":
            raise ValueError(f"Submission requires an editable version with manual release selected. Current state: {state}.")
        args = ("review", "submit", "--version-id", version_id, "--build-id", build["id"])
        intent = asc(*args, "--dry-run")
        if any(not item.get("named") for item in intent.get("reviewItems", [])):
            raise ValueError("The App Review draft also contains other items. Review that submission in App Store Connect.")
        asc(*args, "--confirm")
        print(f"Submitted {selection} for App Review.")
        return

    if action != "release":
        raise ValueError(f"Unknown App Store action {action}.")
    if state in RELEASE_STARTED_STATES:
        print(f"Apple is already distributing {selection} or preparing it for distribution.")
        return
    if state != "PENDING_DEVELOPER_RELEASE":
        raise ValueError(f"Release requires Apple's approval. Current state: {state}.")
    asc("versions", "release", "--version-id", version_id, "--confirm")
    print(f"Requested App Store release of {selection}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=ACTIONS)
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--ipa", type=Path)
    args = parser.parse_args()
    try:
        run(args.action, args.version, args.build, args.ipa)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"App Store release failed: {error}\n")


if __name__ == "__main__":
    main()
