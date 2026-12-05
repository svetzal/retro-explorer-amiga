"""Setup behavior through its command and real download boundaries."""

import hashlib
import json
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path
from unittest.mock import Mock

import pytest
import setup
from conftest import TEST_ROM
from references import ConversionError, ConvertedPage, DoclingGateway, Resource, conversion_profile


class DescribeProjectSetup:
    @pytest.mark.parametrize("target", [None, *setup.TARGETS])
    def should_write_the_index_without_creating_project_notes(
        self, project: Path, target: str | None
    ) -> None:
        arguments = ["--guidance-only"] + (["--target", target] if target else [])

        assert setup.main(arguments, project) == 0

        assert (project / "local/INDEX.md").is_file()
        assert not (project / "local/PROJECT.md").exists()
        assert not (project / "projects").exists()

    def should_leave_owner_projects_untouched(self, project: Path) -> None:
        notes = project / "projects/demo/PROJECT.md"
        notes.parent.mkdir(parents=True)
        notes.write_text("# Demo\nTarget: CoCo 2\nOwner notes.")
        saved = notes.read_bytes()

        assert setup.main(["--guidance-only", "--target", "a500"], project) == 0
        assert setup.main(["--guidance-only", "--target", "a1200"], project) == 0

        assert notes.read_bytes() == saved

    def should_ask_for_the_firmware_target_only_when_copying_firmware(
        self, project: Path, owner_firmware: Callable[[Path], dict[str, str]]
    ) -> None:
        console = Mock(spec=setup.ConsoleGateway)
        console.choose_target.return_value = "a500"
        environ = owner_firmware(project)

        assert setup.main(["--guidance-only"], project, console=console, environ=environ) == 0
        console.choose_target.assert_not_called()
        assert not (project / "local/roms").exists()
        assert setup.main(["--firmware-only"], project, console=console, environ=environ) == 0

        assert (project / "local/roms/kick-test.rom").read_bytes() == TEST_ROM

    def should_explain_a_missing_firmware_target_without_a_traceback(
        self, project: Path, capsys: pytest.CaptureFixture[str]
    ) -> None:
        console = Mock(spec=setup.ConsoleGateway)
        console.choose_target.side_effect = ValueError("Choose a target with --target: a500, a1200")

        result = setup.main(["--firmware-only"], project, console=console)

        assert result == 1
        assert "Choose a target" in capsys.readouterr().err
        assert not (project / "local").exists()

    @pytest.mark.parametrize("value", ["invalid", "0:1", "2:1"])
    def should_reject_invalid_page_ranges_before_writing_anything(
        self, project: Path, value: str
    ) -> None:
        assert setup.main(["--pages", value], project) == 1
        assert not (project / "local").exists()

    @pytest.mark.parametrize("arguments", [["--list"], ["--resource", "unknown"]])
    def should_not_initialize_when_listing_or_rejecting_a_selection(
        self, project: Path, arguments: list[str]
    ) -> None:
        expected = 0 if arguments == ["--list"] else 1
        assert setup.main(arguments, project) == expected
        assert not (project / "local").exists()

    def should_report_damaged_resources_as_unconverted(self, project: Path) -> None:
        directory = project / "local/references/test-book"
        directory.mkdir(parents=True)
        (directory / "source.pdf").write_bytes(b"corrupted")

        result = setup.main(["--target", "a500"], project)

        assert result == 1
        assert "not converted" in (project / "local/INDEX.md").read_text()

    def should_list_web_references_without_downloading_them(
        self,
        project: Path,
        resource: Resource,
        pdf_server: str,
        capsys: pytest.CaptureFixture[str],
    ) -> None:
        online_url = f"{pdf_server}/missing"
        archive_url = "https://web.archive.org/web/20260101/https://example.org/guide"
        web = {
            "kind": "web",
            "id": "web-guide",
            "title": "Web guide",
            "url": online_url,
            "archive_url": archive_url,
            "citation": "Author, 2026.",
            "accessed": "2026-11-24",
            "notes": "Covers sprite programming.",
        }
        pdf = resource.model_copy(update={"url": f"{pdf_server}/reference.pdf"})
        (project / "resources.json").write_text(json.dumps([pdf.model_dump(), web]))
        documents = Mock(spec=DoclingGateway)
        documents.page_count.return_value = 2
        documents.profile.return_value = conversion_profile()
        documents.convert_page.return_value = ConvertedPage(markdown="PDF content", document={})

        assert setup.main(["--list"], project) == 0
        assert f"web-guide: Web guide ({online_url})" in capsys.readouterr().out
        assert setup.main(["--pages", "1:1"], project, documents=documents) == 0
        index = (project / "local/INDEX.md").read_text()
        assert f"Web guide: [web source]({online_url})" in index
        assert f"[Wayback copy]({archive_url})" in index
        assert "references/test-book/text.md" in index
        assert not (project / "local/references/web-guide").exists()

        assert setup.main(["--resource", "web-guide"], project) == 1
        assert "Web references open in a browser: web-guide" in capsys.readouterr().err

    @pytest.mark.parametrize(
        ("extension", "endpoint", "body"),
        [
            ("html", "/guide", b"<article><h1>Copper guide</h1></article>\n"),
            ("txt", "/wall.s", b"draw_wall:\n\trts\n"),
        ],
    )
    def should_cache_web_bytes_and_reuse_them_after_the_source_goes_offline(
        self, project: Path, pdf_server: str, extension: str, endpoint: str, body: bytes
    ) -> None:
        web = {
            "kind": "web",
            "id": "graphics",
            "title": "Graphics reference",
            "url": f"{pdf_server}/missing",
            "citation": "Author, 2026.",
            "accessed": "2026-11-24",
            "notes": "Covers graphics.",
            "content": {"format": extension, "url": pdf_server + endpoint},
        }
        (project / "resources.json").write_text(json.dumps([web]))
        local = project / "local"

        assert setup.main(["--guidance-only"], project) == 0
        assert "to cache a copy" in (local / "INDEX.md").read_text()
        assert not (local / "references").exists()
        assert setup.main(["--resource", "graphics", "--pages", "1:1"], project) == 1
        assert not (local / "references").exists()
        assert setup.main(["--resource", "graphics"], project) == 0
        (cached,) = (local / "references").rglob(f"source.{extension}")
        assert cached.read_bytes() == body
        assert cached.relative_to(local).as_posix() in (local / "INDEX.md").read_text()
        assert setup.main([], project) == 0
        assert cached.read_bytes() == body

        web["content"]["url"] = f"{pdf_server}/mislabelled.pdf"
        (project / "resources.json").write_text(json.dumps([web]))
        assert setup.main(["--resource", "graphics"], project) == 1
        assert "to cache a copy" in (local / "INDEX.md").read_text()
        assert "[local copy]" not in (local / "INDEX.md").read_text()
        assert list((local / "references").rglob(f"source.{extension}")) == [cached]

    def should_keep_failed_conversions_unconverted(self, project: Path, pdf_bytes: bytes) -> None:
        directory = project / "local/references/test-book"
        directory.mkdir(parents=True)
        (directory / "source.pdf").write_bytes(pdf_bytes)
        documents = Mock(spec=DoclingGateway)
        documents.page_count.return_value = 2
        documents.profile.return_value = conversion_profile()
        documents.convert_page.side_effect = ConversionError("model unavailable")

        result = setup.main(["--target", "a500"], project, documents=documents)

        assert result == 1
        assert "not converted" in (project / "local/INDEX.md").read_text()

    def should_convert_only_requested_resources_and_index_all_of_them(
        self,
        project: Path,
        resource: Resource,
        pdf_bytes: bytes,
    ) -> None:
        other = resource.model_copy(update={"id": "other-book"})
        (project / "resources.json").write_text(
            json.dumps([resource.model_dump(), other.model_dump()])
        )
        directory = project / "local/references/other-book"
        directory.mkdir(parents=True)
        (directory / "source.pdf").write_bytes(pdf_bytes)
        documents = Mock(spec=DoclingGateway)
        documents.page_count.return_value = 2
        documents.profile.return_value = conversion_profile()
        documents.convert_page.return_value = ConvertedPage(
            markdown="selected content", document={}
        )

        result = setup.main(
            ["--target", "a500", "--resource", "other-book", "--pages", "1:1"],
            project,
            documents=documents,
        )

        assert result == 0
        assert not (project / "local/references/test-book").exists()
        assert "selected content" in (directory / "text.md").read_text()
        index = (project / "local/INDEX.md").read_text()
        assert "--resource test-book" in index
        assert "references/other-book/text.md" in index

    @pytest.mark.parametrize("damage", ["source", "metadata", "legacy"])
    def should_not_advertise_stale_or_legacy_outputs(
        self,
        project: Path,
        resource: Resource,
        pdf_bytes: bytes,
        damage: str,
    ) -> None:
        directory = project / "local/references/test-book"
        directory.mkdir(parents=True)
        (directory / "source.pdf").write_bytes(pdf_bytes)
        documents = Mock(spec=DoclingGateway)
        documents.page_count.return_value = 2
        documents.profile.return_value = conversion_profile()
        documents.convert_page.return_value = ConvertedPage(markdown="content", document={})
        assert setup.main(["--target", "a500", "--pages", "1:1"], project, documents=documents) == 0
        metadata = directory / "extraction.json"
        record = json.loads(metadata.read_text())
        if damage == "source":
            (directory / "source.pdf").write_bytes(b"damaged")
        elif damage == "metadata":
            record["sha256"] = "0" * 64
        else:
            del record["profile"]
        metadata.write_text(json.dumps(record))

        assert setup.main(["--guidance-only"], project) == 0

        assert "not converted" in (project / "local/INDEX.md").read_text()

    def should_report_unreadable_manifest(
        self, tmp_path: Path, capsys: pytest.CaptureFixture[str]
    ) -> None:
        assert setup.main(["--list"], tmp_path) == 1
        assert "Setup failed" in capsys.readouterr().err

    def should_run_the_script_entry_point(self) -> None:
        result = subprocess.run(
            [sys.executable, str(Path(setup.__file__)), "--list"],
            capture_output=True,
            text=True,
            check=False,
        )
        assert result.returncode == 0
        assert "m68000-prm" in result.stdout


class DescribeManifestValidation:
    @pytest.mark.parametrize(
        "change",
        [
            {"id": "../outside"},
            {"url": "file:///etc/passwd"},
            {"redistribution": ""},
            {"sha256": ""},
            {"title": ""},
            {"kind": "web"},
        ],
    )
    def should_reject_unsafe_or_incomplete_resources(
        self, project: Path, resource: Resource, change: dict[str, str]
    ) -> None:
        data = resource.model_dump() | change
        (project / "resources.json").write_text(json.dumps([data]))

        with pytest.raises(ValueError):
            setup.ProjectStore(project).resources()

    def should_reject_duplicate_identifiers(self, project: Path, resource: Resource) -> None:
        (project / "resources.json").write_text(json.dumps([resource.model_dump()] * 2))

        with pytest.raises(ValueError, match="Duplicate"):
            setup.ProjectStore(project).resources()


class DescribeReferenceDownloads:
    def should_reuse_a_verified_pdf_even_when_its_server_is_unavailable(
        self,
        tmp_path: Path,
        resource: Resource,
        pdf_server: str,
        pdf_bytes: bytes,
    ) -> None:
        gateway = setup.DownloadGateway()
        destination = tmp_path / "reference.pdf"
        remote = resource.model_copy(update={"url": pdf_server + "/reference.pdf"})
        gateway.fetch(remote, destination)
        cached = remote.model_copy(update={"url": pdf_server + "/missing"})

        gateway.fetch(cached, destination)

        assert destination.read_bytes() == pdf_bytes

    def should_reject_a_corrupted_cached_pdf(self, tmp_path: Path, resource: Resource) -> None:
        destination = tmp_path / "reference.pdf"
        destination.write_bytes(b"corrupted")

        with pytest.raises(ValueError, match="checksum mismatch"):
            setup.DownloadGateway().fetch(resource, destination)

        assert destination.read_bytes() == b"corrupted"

    @pytest.mark.parametrize("failure", ["missing", "checksum", "invalid"])
    def should_leave_no_partial_files_after_a_failed_download(
        self,
        tmp_path: Path,
        resource: Resource,
        pdf_server: str,
        failure: str,
    ) -> None:
        changes = {"url": pdf_server + ("/missing" if failure == "missing" else "/reference.pdf")}
        if failure == "checksum":
            changes["sha256"] = "0" * 64
        elif failure == "invalid":
            changes = {
                "url": pdf_server + "/invalid",
                "sha256": hashlib.sha256(b"not a PDF").hexdigest(),
            }
        remote = resource.model_copy(update=changes)

        with pytest.raises((OSError, ValueError)):
            setup.DownloadGateway().fetch(remote, tmp_path / "reference.pdf")

        assert list(tmp_path.iterdir()) == []


class DescribeSystemFileSetup:
    def should_copy_each_named_system_file(
        self,
        project: Path,
        owner_disk: Callable[[Path], dict[str, str]],
        capsys: pytest.CaptureFixture[str],
    ) -> None:
        environ = owner_disk(project)

        result = setup.main(["--system-file", "test-library"], project, environ=environ)

        assert result == 0
        assert "verified Test library" in capsys.readouterr().out
        assert (project / "local/workbench/test-library").is_file()

    def should_explain_an_unknown_file_without_a_traceback(
        self,
        project: Path,
        owner_disk: Callable[[Path], dict[str, str]],
        capsys: pytest.CaptureFixture[str],
    ) -> None:
        owner_disk(project)

        result = setup.main(["--system-file", "nope"], project, environ={})

        assert result == 1
        assert "no system file named 'nope'" in capsys.readouterr().err
