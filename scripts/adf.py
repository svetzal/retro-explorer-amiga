"""Write a bootable OFS floppy image whose startup-sequence runs one program.

The image uses the original file system (OFS) and the Kickstart 1.x boot
block, which Kickstart 1.3 needs. Kickstart 3.1 and 3.2 boot the same image
(measured with Amiberry 8.5.0; see guidance/starter/toolchain.md).
amitools' xdftool builds the whole disk in one pass. Extra files go to the
paths that the project names, and the drawers above them are made first.
`extract` reads one file out of an existing image, such as the owner's
Workbench disk.
"""

import tempfile
from pathlib import Path

from amitools.tools import xdftool

DD_SIZE = "880Ki"
BOOT_CODE = "boot1x"
STARTUP = "s/startup-sequence"
MAX_NAME = 30
SEPARATOR = "+"


class DiskError(ValueError):
    """The disk cannot hold a name, or xdftool failed."""


def check_name(name: str, what: str) -> str:
    if not name or len(name) > MAX_NAME:
        raise DiskError(f"{what} {name!r} must be 1 to {MAX_NAME} characters")
    if any(character in name for character in ":/") or name == SEPARATOR:
        raise DiskError(f"{what} {name!r} may not contain ':' or '/', or be {SEPARATOR!r}")
    return name


def check_path(path: str, reserved: set[str]) -> list[str]:
    """The parts of a disk path such as `libs/icon.library`."""
    parts = path.split("/")
    for part in parts:
        check_name(part, "disk path part")
    if path.lower() in reserved:
        raise DiskError(f"disk path {path!r} is used by the program or its startup-sequence")
    return parts


def drawers_for(paths: list[str]) -> list[str]:
    """Each drawer above the paths, parents first, without `s`, which always exists."""
    drawers: dict[str, str] = {}
    for path in paths:
        parts = path.split("/")
        for depth in range(1, len(parts)):
            drawer = "/".join(parts[:depth])
            drawers.setdefault(drawer.lower(), drawer)
    drawers.pop("s", None)
    return sorted(drawers.values(), key=lambda drawer: drawer.count("/"))


def extra_steps(extras: dict[str, Path], reserved: set[str]) -> list[list[str]]:
    """makedir for each new drawer, then write each file."""
    paths = sorted(extras)
    for path in paths:
        check_path(path, reserved)
    drawers = drawers_for(paths)
    files = {path.lower() for path in paths} | (reserved - {"s"})
    clashes = {drawer.lower() for drawer in drawers} & files
    if clashes:
        raise DiskError(f"disk paths {sorted(clashes)} are both a file and a drawer")
    writes = [["write", str(extras[path]), path] for path in paths]
    return [["makedir", drawer] for drawer in drawers] + writes


def xdftool_args(
    image: Path,
    program: Path,
    label: str,
    startup: Path,
    extras: dict[str, Path] | None = None,
) -> list[str]:
    name = check_name(program.name, "file name")
    steps = [
        ["create", f"size={DD_SIZE}"],
        ["format", check_name(label, "volume label"), "ofs"],
        ["boot", "install", BOOT_CODE],
        ["write", str(program), name],
        ["makedir", "s"],
        ["write", str(startup), STARTUP],
        *extra_steps(extras or {}, {name.lower(), "s", STARTUP}),
    ]
    args = ["-f", "-s", SEPARATOR, str(image)]
    for index, step in enumerate(steps):
        args += ([SEPARATOR] if index else []) + step
    return args


def bootable_adf(
    image: Path, program: Path, label: str, extras: dict[str, Path] | None = None
) -> Path:
    """Write `image` so that the machine boots and runs `program` from the root folder.

    `extras` maps a disk path, such as `libs/icon.library`, to a host file.
    """
    image.parent.mkdir(parents=True, exist_ok=True)
    # xdftool picks the image type from the suffix, so the partial file keeps `.adf`.
    partial = image.with_name(f".{image.stem}.partial.adf")
    with tempfile.TemporaryDirectory(prefix="amiga-adf-") as scratch:
        startup = Path(scratch) / "startup-sequence"
        startup.write_text(f"{program.name}\n")
        code = xdftool.main(xdftool_args(partial, program, label, startup, extras))
    if code != 0:
        partial.unlink(missing_ok=True)
        raise DiskError(f"xdftool failed with exit code {code}")
    partial.replace(image)
    return image


def extract(image: Path, path: str) -> bytes:
    """The bytes of the file at `path` on the disk `image`."""
    with tempfile.TemporaryDirectory(prefix="amiga-adf-") as scratch:
        out = Path(scratch) / "file"
        code = xdftool.main(["-f", str(image), "read", path, str(out)])
        if code != 0 or not out.is_file():
            raise DiskError(f"{image} has no file {path!r} (xdftool exit code {code})")
        return out.read_bytes()
