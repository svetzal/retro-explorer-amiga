"""Original reference fixtures shared by the co-located specifications."""

import hashlib
import http.server
import json
import threading
from collections.abc import Callable, Iterator
from pathlib import Path

import adf
import pytest
from references import Resource


@pytest.fixture
def pdf_bytes() -> bytes:
    """An original two-page PDF: text followed by a blank page."""
    text = b"BT /F1 12 Tf 40 700 Td (Original starter kit test reference.) Tj ET"
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        b"<< /Length " + str(len(text)).encode() + b" >>\nstream\n" + text + b"\nendstream",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>",
    ]
    output = b"%PDF-1.4\n"
    offsets = []
    for number, obj in enumerate(objects, 1):
        offsets.append(len(output))
        output += f"{number} 0 obj\n".encode() + obj + b"\nendobj\n"
    xref = len(output)
    output += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode()
    output += b"".join(f"{offset:010} 00000 n \n".encode() for offset in offsets)
    output += f"trailer\n<< /Size 7 /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    return output


@pytest.fixture
def resource(pdf_bytes: bytes) -> Resource:
    return Resource(
        id="test-book",
        title="Original reference",
        url="https://example.org/test.pdf",
        redistribution="Original test fixture",
        sha256=hashlib.sha256(pdf_bytes).hexdigest(),
    )


@pytest.fixture
def project(tmp_path: Path, resource: Resource) -> Path:
    (tmp_path / "resources.json").write_text(json.dumps([resource.model_dump()]))
    return tmp_path


@pytest.fixture
def book(tmp_path: Path, pdf_bytes: bytes) -> Path:
    (tmp_path / "source.pdf").write_bytes(pdf_bytes)
    return tmp_path


@pytest.fixture
def pdf_server(pdf_bytes: bytes) -> Iterator[str]:
    web = {
        "/guide": ("text/html", b"<article><h1>Copper guide</h1></article>\n"),
        "/wall.s": ("text/plain", b"draw_wall:\n\trts\n"),
    }

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            if self.path in web:
                media_type, body = web.pop(self.path)
                self.send_response(200)
                self.send_header("Content-Type", media_type)
                self.end_headers()
                self.wfile.write(body)
                return
            if self.path in {"/guide", "/wall.s"}:
                self.send_error(410)
                return
            if self.path == "/missing":
                self.send_error(404)
                return
            body = b"not a PDF" if self.path == "/invalid" else pdf_bytes
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            if self.path == "/mislabelled.pdf":
                self.send_header("Content-Type", "text/plain")
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format: str, *args: object) -> None:
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    worker = threading.Thread(target=server.serve_forever)
    worker.start()
    try:
        yield f"http://127.0.0.1:{server.server_port}"
    finally:
        server.shutdown()
        worker.join()
        server.server_close()


# Original bytes standing in for a Kickstart ROM; no licensed content.
TEST_ROM = bytes(range(256)) * 4
TEST_KEY = b"original test key"


def firmware_manifest(encrypted: bool) -> dict:
    return {
        "sources": {
            "TEST_PRODUCT_DIR": {"product": "Test Product", "folder": "the test folder"},
        },
        "key": {"variable": "TEST_PRODUCT_DIR", "path": "rom.key"},
        "roms": {
            "kick-test": {
                "title": "Test Kickstart",
                "size": len(TEST_ROM),
                "sha1": hashlib.sha1(TEST_ROM).hexdigest(),
                "sha256": hashlib.sha256(TEST_ROM).hexdigest(),
                "offers": [
                    {"variable": "TEST_PRODUCT_DIR", "path": "kick.rom", "encrypted": encrypted}
                ],
            }
        },
        "targets": {"a500": ["kick-test"], "a1200": ["kick-test"]},
    }


def encrypt(rom: bytes, key: bytes) -> bytes:
    """Amiga Forever's scheme: a header, then the ROM XORed with the repeated key."""
    return b"AMIROMTYPE1" + bytes(b ^ key[i % len(key)] for i, b in enumerate(rom))


# Original bytes standing in for a library on a Workbench disk.
TEST_LIBRARY = b"original test library" * 8


@pytest.fixture
def owner_disk(tmp_path: Path) -> Callable[[Path], dict[str, str]]:
    """Write a manifest with one system file, and an owner disk image that holds it."""

    def _prepare(project: Path) -> dict[str, str]:
        source = tmp_path / "owner-product"
        (source / "adf").mkdir(parents=True, exist_ok=True)
        program, library = tmp_path / "boot", tmp_path / "test.library"
        program.write_bytes(b"program")
        library.write_bytes(TEST_LIBRARY)
        adf.bootable_adf(source / "adf/wb.adf", program, "wb", {"libs/test.library": library})
        manifest = firmware_manifest(False)
        manifest["files"] = {
            "test-library": {
                "title": "Test library",
                "size": len(TEST_LIBRARY),
                "sha256": hashlib.sha256(TEST_LIBRARY).hexdigest(),
                "disk_path": "libs/test.library",
                "offers": [
                    {
                        "variable": "TEST_PRODUCT_DIR",
                        "path": "adf/wb.adf",
                        "member": "libs/test.library",
                    }
                ],
            }
        }
        (project / "firmware.json").write_text(json.dumps(manifest))
        return {"TEST_PRODUCT_DIR": str(source)}

    return _prepare


@pytest.fixture
def owner_firmware(tmp_path: Path) -> Callable[..., dict[str, str]]:
    """Write a test firmware manifest into a project and an owner source; return the environment."""

    def _prepare(project: Path, *, encrypted: bool = False) -> dict[str, str]:
        source = tmp_path / "owner-product"
        source.mkdir(exist_ok=True)
        rom = encrypt(TEST_ROM, TEST_KEY) if encrypted else TEST_ROM
        (source / "kick.rom").write_bytes(rom)
        (source / "rom.key").write_bytes(TEST_KEY)
        (project / "firmware.json").write_text(json.dumps(firmware_manifest(encrypted)))
        return {"TEST_PRODUCT_DIR": str(source)}

    return _prepare
