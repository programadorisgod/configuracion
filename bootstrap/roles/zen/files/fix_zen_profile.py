#!/usr/bin/env python3
"""Ensure Flatpak Zen Browser points its install hash to the restored profile."""
import configparser
import os
import sys

zen_dir = sys.argv[1]
target_profile = sys.argv[2]
profiles_ini = os.path.join(zen_dir, "profiles.ini")
installs_ini = os.path.join(zen_dir, "installs.ini")

install_hash = None
if os.path.exists(installs_ini):
    inst = configparser.ConfigParser()
    inst.optionxform = str
    inst.read(installs_ini)
    if inst.sections():
        install_hash = inst.sections()[0]
        if inst.get(install_hash, "Default", fallback="") != target_profile:
            inst.set(install_hash, "Default", target_profile)
            inst.set(install_hash, "Locked", "1")
            with open(installs_ini, "w", encoding="utf-8") as fh:
                inst.write(fh)
            print(f"UPDATED installs.ini [{install_hash}] -> {target_profile}")

prof = configparser.ConfigParser()
prof.optionxform = str
if os.path.exists(profiles_ini):
    prof.read(profiles_ini)

if not prof.has_section("General"):
    prof.add_section("General")
prof.set("General", "StartWithLastProfile", "1")
prof.set("General", "Version", "2")

# Find or create Profile0 pointing to target_profile
found_section = None
for sec in prof.sections():
    if sec.startswith("Profile") and prof.get(sec, "Path", fallback="") == target_profile:
        found_section = sec
        break
if not found_section:
    found_section = "Profile0"
    if not prof.has_section(found_section):
        prof.add_section(found_section)
    prof.set(found_section, "Name", "Default (release)")
    prof.set(found_section, "IsRelative", "1")
    prof.set(found_section, "Path", target_profile)
prof.set(found_section, "Default", "1")

if install_hash:
    sec = f"Install{install_hash}"
    if not prof.has_section(sec):
        prof.add_section(sec)
    prof.set(sec, "Default", target_profile)
    prof.set(sec, "Locked", "1")

with open(profiles_ini, "w", encoding="utf-8") as fh:
    prof.write(fh)
print(f"OK profiles.ini -> {target_profile}" + (f" (hash {install_hash})" if install_hash else ""))
