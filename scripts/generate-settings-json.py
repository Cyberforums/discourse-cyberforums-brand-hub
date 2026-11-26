#!/usr/bin/env python3
"""Generate brand_hub_matrix_json from linuxjoy/configs/cyberforums-product-matrix.yml.

Modes:
  --stdout : print compact JSON to stdout (default)
  --write  : update settings.yml default value for brand_hub_matrix_json in place
  --check  : exit 0 iff settings.yml brand_hub_matrix_json matches the matrix YAML
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

import yaml

DEFAULT_MATRIX = Path("/Users/feibisi-studio/Projects/linuxjoy/configs/cyberforums-product-matrix.yml")
REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SETTINGS = REPO_ROOT / "settings.yml"


def build_payload(matrix_path: Path) -> dict[str, Any]:
    with matrix_path.open("r", encoding="utf-8") as fh:
        data = yaml.safe_load(fh)

    products_out: list[dict[str, Any]] = []
    for prod in data.get("products") or []:
        brand = prod.get("brand") or {}
        links = prod.get("links") or {}
        products_out.append(
            {
                "category_id": int(prod["category_id"]),
                "slug": str(prod["slug"]),
                "name": str(prod["name"]),
                "display_name_zh": str(prod["display_name_zh"]),
                "group_box": str(prod["group_box"]),
                "stage": str(prod["stage"]),
                "showcase_wave1": bool(prod.get("showcase_wave1", False)),
                "accent_color": str(brand["accent_color"]),
                "logo_url": brand.get("logo_url"),
                "logo_dark_url": brand.get("logo_dark_url"),
                "tagline": str(brand["tagline"]),
                "links": {
                    "official_url": links.get("official_url"),
                    "docs_url": links.get("docs_url"),
                    "voting_url": links.get("voting_url"),
                    "changelog_url": links.get("changelog_url"),
                },
            }
        )

    return {
        "schema_version": int(data.get("schema_version", 1)),
        "updated_at": str(data.get("updated_at", "")),
        "products": products_out,
    }


def serialize_compact(payload: dict[str, Any]) -> str:
    return json.dumps(payload, ensure_ascii=False, separators=(",", ":"))


def update_settings_file(settings_path: Path, compact_json: str) -> None:
    with settings_path.open("r", encoding="utf-8") as fh:
        settings_data = yaml.safe_load(fh)

    if "brand_hub_matrix_json" not in settings_data:
        raise KeyError("brand_hub_matrix_json missing from settings.yml")

    settings_data["brand_hub_matrix_json"]["default"] = compact_json

    with settings_path.open("w", encoding="utf-8") as fh:
        yaml.safe_dump(
            settings_data,
            fh,
            allow_unicode=True,
            sort_keys=False,
            width=100000,
        )


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync cyberforums-product-matrix.yml into settings.yml")
    parser.add_argument("--matrix", type=Path, default=DEFAULT_MATRIX)
    parser.add_argument("--settings", type=Path, default=DEFAULT_SETTINGS)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--stdout", action="store_true", help="Print JSON to stdout")
    mode.add_argument("--write", action="store_true", help="Write generated JSON into settings.yml")
    mode.add_argument("--check", action="store_true", help="Verify settings.yml is in sync with matrix YAML")
    args = parser.parse_args()

    if not args.matrix.is_file():
        print(f"[FAIL] Matrix file not found: {args.matrix}", file=sys.stderr)
        return 1

    payload = build_payload(args.matrix)
    compact = serialize_compact(payload)

    if args.write:
        update_settings_file(args.settings, compact)
        print(
            f"[OK] Synced {len(payload['products'])} products into {args.settings} "
            f"({len(compact.encode('utf-8'))} bytes JSON)"
        )
        return 0

    if args.check:
        with args.settings.open("r", encoding="utf-8") as fh:
            current_settings = yaml.safe_load(fh)
        current_raw = current_settings.get("brand_hub_matrix_json", {}).get("default", "")
        try:
            current_obj = json.loads(current_raw)
        except json.JSONDecodeError as exc:
            print(f"[FAIL] settings.yml brand_hub_matrix_json is invalid JSON: {exc}", file=sys.stderr)
            return 1
        if current_obj != payload:
            print(
                "[FAIL] Drift detected: settings.yml brand_hub_matrix_json does not match "
                f"{args.matrix}. Run scripts/generate-settings-json.py --write",
                file=sys.stderr,
            )
            return 1
        print(f"[PASS] settings.yml brand_hub_matrix_json matches matrix ({len(payload['products'])} products)")
        return 0

    print(compact)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
