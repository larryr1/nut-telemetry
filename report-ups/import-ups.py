#/bin/python3

# import-ups
# This script is used to import UPS devices into the NUT server configuration.
# Larry Rowe on 2/12/2026, with AI assistance.

# 1. Scan the usb bus for ups devices
# 2. For each device found, if it has not been added to the configuration, prompt the user for the ups name and description
# 3. Write the ups name and description to the ups.conf file

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path


SECTION_RE = re.compile(r"^\s*\[([^]]+)\]\s*(?:[#;].*)?$")
SETTING_RE = re.compile(r"^\s*([A-Za-z0-9_.-]+)\s*=\s*(.*?)\s*(?:[#;].*)?$")
IDENTITY_KEYS = {"serial", "vendorid", "productid", "bus", "device", "busport"}


def parse_sections(text):
	"""Return config sections as (name, original lines, normalized settings)."""
	sections = []
	name = None
	lines = []
	settings = {}

	def save_section():
		if name is not None:
			sections.append((name, lines[:], settings.copy()))

	for line in text.splitlines():
		match = SECTION_RE.match(line)
		if match:
			save_section()
			name = match.group(1).strip()
			lines = [line]
			settings = {}
			continue
		if name is not None:
			lines.append(line)
			setting = SETTING_RE.match(line)
			if setting:
				value = setting.group(2).strip().strip('"\'')
				settings[setting.group(1).lower()] = value
	save_section()
	return sections


def same_device(candidate, configured):
	candidate_ids = {key: candidate[key].lower() for key in IDENTITY_KEYS if candidate.get(key)}
	configured_ids = {key: configured[key].lower() for key in IDENTITY_KEYS if configured.get(key)}
	if "serial" in candidate_ids and "serial" in configured_ids:
		return candidate_ids["serial"] == configured_ids["serial"]
	common = candidate_ids.keys() & configured_ids.keys()
	if "vendorid" in common and "productid" in common:
		return all(candidate_ids[key] == configured_ids[key] for key in common)
	return False


def main():
	parser = argparse.ArgumentParser(description="Import USB UPS devices into ups.conf")
	parser.add_argument("--config", default="/etc/nut/ups.conf", help="path to ups.conf")
	args = parser.parse_args()
	config_path = Path(args.config)

	try:
		scan = subprocess.run(
			["nut-scanner", "-U"], check=True, capture_output=True, text=True
		)
	except FileNotFoundError:
		print("nut-scanner was not found; install NUT's scanner utility.", file=sys.stderr)
		return 1
	except subprocess.CalledProcessError as error:
		message = error.stderr.strip() or str(error)
		print(f"USB scan failed: {message}", file=sys.stderr)
		return 1

	devices = parse_sections(scan.stdout)
	if not devices:
		print("No USB UPS devices found.")
		return 0

	try:
		original = config_path.read_text() if config_path.exists() else ""
	except OSError as error:
		print(f"Cannot read {config_path}: {error}", file=sys.stderr)
		return 1

	configured = parse_sections(original)
	added = 0
	for scanner_name, device_lines, device_settings in devices:
		if any(same_device(device_settings, settings) for _, _, settings in configured):
			print(f"Already configured: {scanner_name}")
			continue

		while True:
			name = input(f"UPS name for {scanner_name}: ").strip()
			if not re.fullmatch(r"[A-Za-z0-9_.-]+", name):
				print("Use only letters, numbers, underscores, dots, and hyphens.")
			elif any(name == existing_name for existing_name, _, _ in configured):
				print(f"The UPS name '{name}' is already in use.")
			else:
				break
		description = input(f"Description for {name}: ").strip()

		body = [f"[{name}]", f"    desc = {json.dumps(description)}"]
		for line in device_lines[1:]:
			if line.strip() and not line.lstrip().startswith(("#", ";")):
				body.append(line)
		section_text = "\n".join(body) + "\n"
		try:
			with config_path.open("a", encoding="utf-8") as config_file:
				if original and not original.endswith("\n"):
					config_file.write("\n")
				config_file.write("\n" + section_text)
			original += "\n" + section_text
		except OSError as error:
			print(f"Cannot write {config_path}: {error}", file=sys.stderr)
			return 1

		configured.append((name, body, device_settings))
		added += 1
		print(f"Added {name} to {config_path}")

	if not added:
		print("No new UPS devices to add.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())

