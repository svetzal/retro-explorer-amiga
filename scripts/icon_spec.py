"""Workbench icons made from pictures: the bytes, the pens and the settings."""

from pathlib import Path

import icon
import pytest
from PIL import Image
from pydantic import ValidationError

# A 3 x 2 picture: pens 0 1 2 / 3 0 1.
PICTURE = [[0, 1, 2], [3, 0, 1]]
# Plane 0 holds bit 0 of each pen, plane 1 bit 1; each row is one 16-bit word.
PLANES = bytes.fromhex("4000a00020008000")
IMAGE = bytes.fromhex("0000 0000 0003 0002 0002 00000001 03 00 00000000") + PLANES


def palette_picture(path: Path, pens: list[list[int]]) -> Path:
    image = Image.new("P", (len(pens[0]), len(pens)))
    image.putpalette([10, 10, 10, 20, 20, 20, 30, 30, 30, 40, 40, 40, 50, 50, 50])
    image.putdata([pen for row in pens for pen in row])
    image.save(path)
    return path


class DescribePlanes:
    def should_put_bit_0_in_plane_0_and_bit_1_in_plane_1(self) -> None:
        assert icon.planes(PICTURE) == PLANES

    def should_round_each_row_up_to_whole_words(self) -> None:
        picture = [[1] * 17]

        assert icon.planes(picture) == bytes.fromhex("ffff800000000000")


class DescribeInfoFile:
    def should_write_a_tool_icon_with_its_tool_types(self) -> None:
        settings = icon.Icon(picture="p.png", tool_types=["A=1", "BB"], stack=8192)

        data = icon.info_file(settings, PICTURE)

        assert data[:4] == bytes.fromhex("e310 0001")
        assert data[12:22] == bytes.fromhex("0003 0003 0004 0003 0001")  # 3 x 2+1, flags
        assert data[22:30] == bytes.fromhex("00000001 00000000")  # image 1, no image 2
        assert data[44:48] == bytes(4)  # gg_UserData
        assert data[48] == 3  # WBTOOL
        assert data[50:58] == bytes.fromhex("00000000 00000001")  # no default tool, tool types
        assert data[58:66] == bytes.fromhex("80000000 80000000")
        assert data[66:78] == bytes.fromhex("00000000 00000000 00002000")
        assert data[78:] == IMAGE + bytes.fromhex("0000000c 00000004") + b"A=1\0" + (
            bytes.fromhex("00000003") + b"BB\0"
        )

    def should_write_a_project_icon_with_its_default_tool(self) -> None:
        settings = icon.Icon(picture="p.png", type="project", default_tool="game")

        data = icon.info_file(settings, PICTURE)

        assert data[48] == 4  # WBPROJECT
        assert data[50:58] == bytes.fromhex("00000001 00000000")
        assert data[78:] == IMAGE + bytes.fromhex("00000005") + b"game\0"

    def should_write_the_selected_image_after_the_first(self) -> None:
        settings = icon.Icon(picture="p.png", selected="s.png", highlight="image")
        selected = [[3, 3, 3], [0, 0, 0]]

        data = icon.info_file(settings, PICTURE, selected)

        assert data[16:18] == bytes.fromhex("0006")  # GADGIMAGE + GADGHIMAGE
        assert data[26:30] == bytes.fromhex("00000001")
        assert data[78 + len(IMAGE) :] == IMAGE[:20] + bytes.fromhex("e0000000e0000000")

    def should_write_a_position_and_the_backfill_mode(self) -> None:
        settings = icon.Icon(picture="p.png", position=(10, 20), highlight="backfill")

        data = icon.info_file(settings, PICTURE)

        assert data[16:18] == bytes.fromhex("0005")
        assert data[58:66] == bytes.fromhex("0000000a 00000014")

    def should_refuse_an_empty_picture_or_a_missing_selected_picture(self) -> None:
        with pytest.raises(icon.IconError, match="empty"):
            icon.info_file(icon.Icon(picture="p.png"), [])
        with pytest.raises(icon.IconError, match="none was given"):
            icon.info_file(icon.Icon(picture="p.png", selected="s", highlight="image"), PICTURE)


class DescribeSettings:
    @pytest.mark.parametrize(
        "fields, message",
        [
            ({"selected": "s.png"}, "highlight 'image'"),
            ({"highlight": "image"}, "highlight 'image'"),
            ({"default_tool": "game"}, "only a project"),
            ({"pens": ["#000000"]}, "pens must be"),
            ({"pens": ["#00000g", "#000000", "#000000", "#000000"]}, "pens must be"),
            ({"tool_types": ["X" * 128]}, "longer than 127"),
            ({"stack": -1}, "greater than or equal"),
        ],
    )
    def should_refuse_settings_that_make_no_valid_icon(self, fields: dict, message: str) -> None:
        with pytest.raises(ValidationError, match=message):
            icon.Icon(picture="p.png", **fields)


class DescribeReadPicture:
    def should_use_the_palette_index_as_the_pen(self, tmp_path: Path) -> None:
        path = palette_picture(tmp_path / "p.png", PICTURE)

        assert icon.read_picture(path, None) == PICTURE

    def should_map_each_colour_to_the_pen_that_has_it(self, tmp_path: Path) -> None:
        path = tmp_path / "p.png"
        Image.new("RGB", (2, 1), (255, 255, 255)).save(path)

        pens = ["#000000", "#ffffff", "#ff0000", "#00ff00"]

        assert icon.read_picture(path, pens) == [[1, 1]]

    def should_name_a_pixel_that_is_not_a_pen(self, tmp_path: Path) -> None:
        palette = palette_picture(tmp_path / "p.png", [[0, 4]])
        rgb = tmp_path / "q.png"
        Image.new("RGB", (1, 1), (1, 2, 3)).save(rgb)

        with pytest.raises(icon.IconError, match=r"pixel \(1, 0\) 4 is not pen"):
            icon.read_picture(palette, None)
        with pytest.raises(icon.IconError, match=r"\(1, 2, 3\) is not pen"):
            icon.read_picture(rgb, ["#000000"] * 4)

    def should_ask_for_pens_for_a_picture_without_a_palette(self, tmp_path: Path) -> None:
        path = tmp_path / "p.png"
        Image.new("RGB", (1, 1)).save(path)

        with pytest.raises(icon.IconError, match="give the colours of pens"):
            icon.read_picture(path, None)

    def should_report_a_file_that_is_not_a_picture(self, tmp_path: Path) -> None:
        path = tmp_path / "p.png"
        path.write_text("no picture")

        with pytest.raises(icon.IconError, match="p.png"):
            icon.read_picture(path, None)


class DescribeCommandLine:
    def should_write_the_info_file(
        self, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
    ) -> None:
        monkeypatch.chdir(tmp_path)
        palette_picture(tmp_path / "p.png", PICTURE)
        palette_picture(tmp_path / "s.png", PICTURE)
        argv = ["p.png", "out/p.info", "--selected", "s.png", "--tool-type", "A=1"]

        code = icon.main([*argv, "--stack", "4096", "--position", "1,2"])

        data = (tmp_path / "out/p.info").read_bytes()
        assert code == 0
        assert data[16:18] == bytes.fromhex("0006")
        assert data[58:66] == bytes.fromhex("00000001 00000002")
        assert data.endswith(b"A=1\0")
        assert "out/p.info" in capsys.readouterr().out

    def should_explain_a_failure_and_write_nothing(
        self, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
    ) -> None:
        monkeypatch.chdir(tmp_path)
        Image.new("RGB", (1, 1)).save(tmp_path / "p.png")

        code = icon.main(["p.png", "p.info", "--type", "project", "--pens", "#000000"])

        assert code == 1
        assert "icon failed" in capsys.readouterr().err
        assert not (tmp_path / "p.info").exists()
