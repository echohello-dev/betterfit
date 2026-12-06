#!/usr/bin/env python3
"""Prepare and archive an explicitly configured iOS build."""

import argparse
import base64
import ipaddress
import json
import os
from pathlib import Path
import plistlib
import re
import struct
import subprocess
from urllib.parse import urlsplit
from uuid import UUID


BUNDLE_ID = "dev.echohello.BetterFit"


def validate_versions(version, build):
    if not re.fullmatch(r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)", version):
        raise ValueError("Version must contain three period-separated integers.")
    if not re.fullmatch(r"[1-9][0-9]{0,3}(?:\.(?:0|[1-9][0-9]?)){0,2}", build):
        raise ValueError("Build must use up to three integers, limited to 4, 2 and 2 digits.")


def validate_icon_png(data):
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError("App icons must be valid opaque PNG files.")
    width, height = struct.unpack(">II", data[16:24])
    if data[25] not in (0, 2, 3):
        raise ValueError("App icons must not contain an alpha channel; use an opaque source export.")
    offset = 8
    while offset + 12 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        if offset + 12 + length > len(data):
            break
        if kind == b"tRNS":
            raise ValueError("App icons must not contain transparency.")
        if kind == b"IEND" and width > 0 and height > 0:
            return width, height
        offset += length + 12
    raise ValueError("App icon PNG structure is incomplete.")


def validate_icon_catalog(catalog):
    manifest = json.loads((catalog / "Contents.json").read_text())
    marketing_found = False
    for image in manifest["images"]:
        filename = image.get("filename")
        if not filename:
            continue
        dimensions = validate_icon_png((catalog / filename).read_bytes())
        if image.get("idiom") == "ios-marketing":
            marketing_found = True
            if dimensions != (1024, 1024):
                raise ValueError("The marketing icon must be an opaque 1024 x 1024 PNG.")
    if not marketing_found:
        raise ValueError("The iOS marketing icon is missing.")


def validate_compiled_icons(metadata):
    icons = [entry for entry in metadata if entry.get("Name") == "AppIcon"
             and entry.get("PixelWidth") == 1024 and entry.get("PixelHeight") == 1024]
    if not icons or any(entry.get("Opaque") is not True for entry in icons):
        raise ValueError("The compiled 1024px AppIcon must be present and opaque.")


def public_configuration(backend, config_path):
    if backend == "guest":
        if config_path is not None:
            raise ValueError("Guest archives must not receive a cloud configuration file.")
        return {"SUPABASE_URL": "", "SUPABASE_ANON_KEY": ""}
    if config_path is None:
        raise ValueError("Cloud archives require an explicit public configuration JSON file.")
    try:
        data = json.loads(Path(config_path).read_text())
    except (OSError, ValueError):
        raise ValueError("Unable to read public configuration JSON.") from None
    if not isinstance(data, dict) or set(data) != {"SUPABASE_URL", "SUPABASE_ANON_KEY"}:
        raise ValueError("Configuration must contain only SUPABASE_URL and SUPABASE_ANON_KEY.")
    if any(not isinstance(value, str) or not value for value in data.values()):
        raise ValueError("Both public configuration values must be non-empty strings.")
    try:
        url = urlsplit(data["SUPABASE_URL"])
        host = (url.hostname or "").lower().rstrip(".")
        _ = url.port
    except ValueError:
        raise ValueError("The cloud endpoint is invalid.") from None
    try:
        address = ipaddress.ip_address(host)
    except ValueError:
        address = None
    valid = (
        url.scheme == "https" and bool(host) and not url.username and not url.password
        and not url.query and not url.fragment
        and not host.endswith((".localhost", ".local", ".internal", ".test", ".invalid", ".example"))
        and host != "localhost" and "." in host
        and (address is None or address.is_global)
        and bool(re.fullmatch(r"https://[A-Za-z0-9.:/_-]+", data["SUPABASE_URL"]))
    )
    if not valid:
        raise ValueError("Cloud archives require a public HTTPS endpoint without credentials or query parameters.")
    key = data["SUPABASE_ANON_KEY"]
    if re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key):
        return data
    if re.fullmatch(r"[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+", key):
        try:
            payload = json.loads(base64.urlsafe_b64decode(key.split(".")[1] + "==="))
            if isinstance(payload, dict) and payload.get("role") == "anon":
                return data
        except (ValueError, UnicodeDecodeError):
            pass
    raise ValueError("Cloud archives require a publishable key or anon-role JWT, never a secret/service-role key.")


def prepare(output, version, build, team, backend, configuration, app_store_profile=None):
    validate_versions(version, build)
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("A ten-character Apple Developer team ID is required.")
    settings = {
        "MARKETING_VERSION": version, "CURRENT_PROJECT_VERSION": build,
        "DEVELOPMENT_TEAM": team, "BETTERFIT_BACKEND": backend,
        "BETTERFIT_SUPABASE_URL": configuration["SUPABASE_URL"].replace("://", ":/$()/"),
        "BETTERFIT_SUPABASE_ANON_KEY": configuration["SUPABASE_ANON_KEY"],
    }
    export_options = {
        "method": "app-store-connect", "destination": "export", "teamID": team,
        "signingStyle": "automatic", "manageAppVersionAndBuildNumber": False,
        "testFlightInternalTestingOnly": True, "uploadSymbols": True,
    }
    if app_store_profile is not None:
        profile_id = str(UUID(app_store_profile)).upper()
        settings["BETTERFIT_APP_STORE_PROFILE"] = profile_id
        export_options.update(
            signingStyle="manual",
            signingCertificate="Apple Distribution",
            provisioningProfiles={BUNDLE_ID: profile_id},
            testFlightInternalTestingOnly=False,
        )
    output.mkdir(parents=True, exist_ok=False)
    config = output / "Release.xcconfig"
    config.write_text("".join(f"{key} = {value}\n" for key, value in settings.items()))
    config.chmod(0o600)
    (output / "ExportOptions.plist").write_bytes(plistlib.dumps(export_options))
    return config


def validate_archive(archive, version, build, backend, configuration):
    apps = list((archive / "Products/Applications").glob("*.app"))
    if len(apps) != 1:
        raise ValueError("Archive must contain exactly one iOS app.")
    app = apps[0]
    info = plistlib.loads((app / "Info.plist").read_bytes())
    expected = {
        "CFBundleIdentifier": BUNDLE_ID, "CFBundleShortVersionString": version,
        "CFBundleVersion": build, "BetterFitBackend": backend, **configuration,
    }
    if any(info.get(key, "") != value for key, value in expected.items()):
        raise ValueError("Archived app identity, version or backend differs from the requested configuration.")
    if not (app / "PrivacyInfo.xcprivacy").is_file():
        raise ValueError("The app privacy manifest is missing from the archive.")
    if any(p.suffix in {".p8", ".p12"} or p.name.startswith(".env") for p in app.rglob("*")):
        raise ValueError("The archive contains a credential file.")
    return app


def redact(log, configuration):
    for value in configuration.values():
        if value:
            for rendered in [value, value.replace("://", ":/$()/")]:
                log = log.replace(rendered, "<redacted-public-config>")
    return log


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--backend", choices=["guest", "supabase"], required=True)
    parser.add_argument("--public-config", type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--team", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--app-store-profile", help="UUID of an installed App Store provisioning profile")
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    try:
        root = Path(__file__).resolve().parent.parent
        configuration = public_configuration(args.backend, args.public_config)
        validate_icon_catalog(root / "Apps/iOS/BetterFitApp/Assets.xcassets/AppIcon.appiconset")
        output = args.output.resolve()
        config = prepare(
            output, args.version, args.build, args.team, args.backend, configuration,
            args.app_store_profile,
        )
        if args.prepare_only:
            print("Prepared validated configuration and export options.")
            return
        environment = {**os.environ, "DEVELOPMENT_TEAM": args.team}
        generation = subprocess.run(
            ["mise", "run", "ios:gen"], cwd=root, env=environment, capture_output=True
        )
        if generation.returncode:
            # The development scheme script can print .env values. Never relay its output.
            raise ValueError("Project generation failed; inspect the mise generation setup locally.")
        build_configuration = "AppStore" if args.app_store_profile else "Release"
        provisioning_options = [] if args.app_store_profile else ["-allowProvisioningUpdates"]
        print(f"Archiving {build_configuration} for iOS devices.", flush=True)
        archive = output / "BetterFit.xcarchive"
        result = subprocess.run([
            "xcodebuild", "-project", "Apps/iOS/BetterFit.xcodeproj", "-scheme", "BetterFit",
            "-configuration", build_configuration, "-destination", "generic/platform=iOS",
            "-xcconfig", str(config), "-archivePath", str(archive),
            *provisioning_options, "archive",
        ], cwd=root, env=environment, capture_output=True, text=True)
        log = redact(result.stdout + result.stderr, configuration)
        (output / "archive.log").write_text(log)
        if result.returncode:
            raise ValueError("Archive failed; inspect archive.log in the output directory.")
        app = validate_archive(archive, args.version, args.build, args.backend, configuration)
        assets = subprocess.run(
            ["xcrun", "assetutil", "--info", str(app / "Assets.car")], capture_output=True, text=True
        )
        if assets.returncode:
            raise ValueError("Unable to inspect the archived app icon metadata.")
        validate_compiled_icons(json.loads(assets.stdout))
        print(f"Validated {BUNDLE_ID} {args.version} ({args.build}), backend {args.backend}.")
    except (ValueError, OSError, plistlib.InvalidFileException) as error:
        parser.exit(1, f"Release preparation failed: {error}\n")


if __name__ == "__main__":
    main()
