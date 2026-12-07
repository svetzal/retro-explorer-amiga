# Changelog

This file lists the changes to the starter in each release. The format is
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The version numbers
follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html). The version
is in `pyproject.toml`. Each SYSTEM session adds its changes here before it
ends. [The system guide](guidance/starter/system.md) gives the procedure.

## [Unreleased]

## [0.4.1] - 2026-12-06

### Added

- The toolchain guide tells how to open a disk image from outside a project:
  for example, a hard disk image for a SCSI card emulator. Boot a copy, add `-G`
  and use `--dump-config` to examine the settings.

## [0.4.0] - 2026-12-05

### Added

- Put more files on a project's boot disk. A `[disk]` table in
  `amiga.toml` names files from the project folder, system files and
  icons. A variant can have its own `disk` table. Read the project settings
  in `guidance/starter/toolchain.md`.
- Make a Workbench icon from a picture of up to 4 colours with
  `scripts/icon.py`. An icon table in `[disk]` makes the icon at each build
  and puts it beside the program.
- Copy a system file out of your own Workbench disk image with
  `setup.py --system-file <name>`. The first one is `wb13-icon-library`:
  icon.library 34.2 from the Workbench 1.3 disk of Amiga Forever. Kickstart
  1.3 does not have icon.library in ROM.
- The `workbench-icon` example and the Workbench icons guide. The example
  checks icons on Kickstart 3.1 and on Kickstart 1.3 with icon.library
  34.2.

### Changed

- `AMIGA_FOREVER_DIR` now also supplies files from `Shared/adf/`.

## [0.3.0] - 2026-11-24

<!-- markdownlint-configure-file { "MD024": { "siblings_only": true } } -->

### Added

- The resource manifest lists web references alongside PDFs. Use
  `setup.py --list` to find Commodore documents and sources for game and
  demo graphics. The local reference index includes links to Wayback copies.
- Use `setup.py --resource ID` to cache HTML, plain text and source code.
  The index links to each local copy.

## [0.2.0] - 2026-11-16

This is the first release. The git history has the changes before it.

### Added

- SYSTEM mode, for changes to the starter itself. It starts only when the
  owner asks for it by name. Read `guidance/starter/system.md`.
- `scripts/release.py`: makes sure that the version in `pyproject.toml`,
  `uv.lock` and this file is the same, and prints the notes of a release.

### Changed

- A lab answers programming questions only. It does not add abilities to
  `scripts/amiga.py`. Changes to tools are SYSTEM work.
