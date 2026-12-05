"""Bootable floppy images, read back with amitools."""

from pathlib import Path

import adf
import pytest
from amitools.fs.ADFSVolume import ADFSVolume
from amitools.fs.blkdev.BlkDevFactory import BlkDevFactory
from amitools.fs.FSString import FSString


def read_disk(image: Path) -> tuple[str, dict[str, bytes], bytes]:
    device = BlkDevFactory().open(str(image), read_only=True)
    try:
        volume = ADFSVolume(device)
        volume.open()
        files = {name: volume.read_file(FSString(name)) for name in ("demo", "s/startup-sequence")}
        label = volume.get_volume_name().get_unicode()
        volume.close()
        boot = device.read_block(0) + device.read_block(1)
    finally:
        device.close()
    return label, files, boot


class DescribeBootableAdf:
    def should_write_a_bootable_ofs_disk_that_runs_the_program(self, tmp_path: Path) -> None:
        program = tmp_path / "demo"
        program.write_bytes(b"\x00\x00\x03\xf3program")

        image = adf.bootable_adf(tmp_path / "out/demo.adf", program, "demo")

        label, files, boot = read_disk(image)
        assert image.stat().st_size == 901120
        assert label == "demo"
        assert files == {"demo": program.read_bytes(), "s/startup-sequence": b"demo\n"}
        assert boot[:4] == b"DOS\x00"  # OFS
        assert not list(image.parent.glob(".*partial*"))

    @pytest.mark.parametrize("name", ["", "a" * 31, "dh0:demo", "+"])
    def should_refuse_a_name_the_disk_cannot_hold(self, tmp_path: Path, name: str) -> None:
        program = tmp_path / "demo"
        program.write_bytes(b"x")

        with pytest.raises(adf.DiskError):
            adf.bootable_adf(tmp_path / "x.adf", program, name)

    def should_report_an_xdftool_failure_and_leave_no_partial_file(self, tmp_path: Path) -> None:
        with pytest.raises(adf.DiskError, match="exit code"):
            adf.bootable_adf(tmp_path / "x.adf", tmp_path / "missing", "x")

        assert list(tmp_path.iterdir()) == []


def read_files(image: Path, names: list[str]) -> dict[str, bytes]:
    device = BlkDevFactory().open(str(image), read_only=True)
    try:
        volume = ADFSVolume(device)
        volume.open()
        files = {name: volume.read_file(FSString(name)) for name in names}
        volume.close()
    finally:
        device.close()
    return files


class DescribeExtraFiles:
    def should_write_each_file_and_make_the_drawers_above_it(self, tmp_path: Path) -> None:
        program = tmp_path / "demo"
        program.write_bytes(b"program")
        library = tmp_path / "icon.library"
        library.write_bytes(b"library")
        info = tmp_path / "demo.info"
        info.write_bytes(b"\xe3\x10icon")
        extras = {"libs/icon.library": library, "demo.info": info, "a/b/c.txt": info}

        image = adf.bootable_adf(tmp_path / "out/demo.adf", program, "demo", extras)

        files = read_files(image, ["demo", "demo.info", "libs/icon.library", "a/b/c.txt"])
        assert files == {
            "demo": b"program",
            "demo.info": b"\xe3\x10icon",
            "libs/icon.library": b"library",
            "a/b/c.txt": b"\xe3\x10icon",
        }

    def should_make_parent_drawers_before_their_children(self) -> None:
        steps = adf.extra_steps({"a/b/c": Path("x"), "s/extra": Path("y")}, {"demo", "s"})

        assert steps[:2] == [["makedir", "a"], ["makedir", "a/b"]]
        assert ["makedir", "s"] not in steps

    @pytest.mark.parametrize(
        "extras, message",
        [
            ({"demo": "x"}, "used by the program"),
            ({"S/Startup-Sequence": "x"}, "used by the program"),
            ({"libs": "x", "libs/a.library": "y"}, "both a file and a drawer"),
            ({"demo/x": "y"}, "both a file and a drawer"),
            ({"df0:x": "y"}, "may not contain"),
            ({"a//b": "y"}, "must be 1 to"),
        ],
    )
    def should_refuse_a_path_that_the_disk_cannot_hold(
        self, extras: dict[str, str], message: str
    ) -> None:
        reserved = {"demo", "s", adf.STARTUP}

        with pytest.raises(adf.DiskError, match=message):
            adf.extra_steps({path: Path(source) for path, source in extras.items()}, reserved)


class DescribeExtract:
    def should_read_a_file_from_an_image(self, tmp_path: Path) -> None:
        program = tmp_path / "demo"
        program.write_bytes(b"program")
        library = tmp_path / "icon.library"
        library.write_bytes(b"library bytes")
        image = adf.bootable_adf(tmp_path / "wb.adf", program, "wb", {"libs/icon.library": library})

        assert adf.extract(image, "libs/icon.library") == b"library bytes"

    def should_name_a_file_that_the_image_does_not_hold(self, tmp_path: Path) -> None:
        program = tmp_path / "demo"
        program.write_bytes(b"program")
        image = adf.bootable_adf(tmp_path / "wb.adf", program, "wb")

        with pytest.raises(adf.DiskError, match="no file 'libs/missing.library'"):
            adf.extract(image, "libs/missing.library")
