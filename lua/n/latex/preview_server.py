"""Serve one VimTeX PDF through PDF.js to the ChromeOS host browser."""

import argparse
import json
import mimetypes
import os
from pathlib import Path
import re
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote, urlsplit


PDFJS_ROOT = Path("/usr/share/javascript/pdf").resolve()
PDFJS_SHARED_ROOT = Path("/usr/share/pdf.js").resolve()
CLIENT_SCRIPT = Path(__file__).with_name("preview_client.js")
PREVIEW_STYLES = Path(__file__).with_name("preview.css")


def synctex_fields(output):
    return dict(re.findall(r"^([A-Za-z]+):(.*)$", output, re.MULTILINE))


def vim_string(value):
    return "'" + value.replace("'", "''") + "'"


class PreviewServer(ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, pdf, editor, parent_pid, port):
        super().__init__(("127.0.0.1", port), PreviewHandler)
        self.pdf = Path(pdf).resolve()
        self.editor = editor
        self.parent_pid = parent_pid
        self.focus = None
        self.focus_id = 0
        self.state_lock = threading.Lock()


class PreviewHandler(BaseHTTPRequestHandler):
    server: PreviewServer

    def log_message(self, _format, *_args):
        pass

    def reply(self, status, body, content_type="text/plain; charset=utf-8"):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def json_reply(self, status, data):
        self.reply(status, json.dumps(data).encode("utf-8"), "application/json")

    def do_GET(self):
        path = unquote(urlsplit(self.path).path)

        if path == "/health":
            return self.reply(200, b"ok")

        if path == "/state":
            try:
                stat = self.server.pdf.stat()
                version = f"{stat.st_mtime_ns}-{stat.st_size}"
            except FileNotFoundError:
                version = None
            with self.server.state_lock:
                focus = self.server.focus
            return self.json_reply(200, {"version": version, "focus": focus})

        if path == "/document.pdf":
            try:
                with self.server.pdf.open("rb") as pdf:
                    data = pdf.read()
            except FileNotFoundError:
                return self.reply(404, b"PDF has not been compiled yet")
            return self.reply(200, data, "application/pdf")

        if path == "/preview-client.js":
            return self.reply(200, CLIENT_SCRIPT.read_bytes(), "application/javascript")

        if path == "/preview.css":
            return self.reply(200, PREVIEW_STYLES.read_bytes(), "text/css; charset=utf-8")

        if path == "/web/viewer.html":
            html = (PDFJS_ROOT / "web/viewer.html").read_text(encoding="utf-8")
            html = html.replace(
                '<link rel="stylesheet" href="viewer.css">',
                '<link rel="stylesheet" href="viewer.css">\n'
                '<link rel="stylesheet" href="/preview.css">',
            )
            html = html.replace(
                "</body>",
                '<script src="/preview-client.js"></script>\n</body>',
            )
            return self.reply(200, html.encode("utf-8"), "text/html; charset=utf-8")

        if path.startswith(("/web/", "/build/")):
            file = (PDFJS_ROOT / path.lstrip("/")).resolve()
            inside_pdfjs = file.is_relative_to(PDFJS_ROOT) or file.is_relative_to(PDFJS_SHARED_ROOT)
            if not inside_pdfjs or not file.is_file():
                return self.reply(404, b"Not found")
            mime = mimetypes.guess_type(file.name)[0] or "application/octet-stream"
            return self.reply(200, file.read_bytes(), mime)

        return self.reply(404, b"Not found")

    def do_POST(self):
        path = urlsplit(self.path).path
        if path not in ("/forward", "/inverse"):
            return self.reply(404, b"Not found")
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if length > 8192 or length < 2:
                raise ValueError("Invalid request size")
            request = json.loads(self.rfile.read(length))
            if path == "/forward":
                return self.forward(request)
            return self.inverse(request)
        except (ValueError, TypeError, KeyError) as error:
            return self.json_reply(400, {"error": str(error)})

    def forward(self, request):
        source = str(Path(request["source"]).resolve())
        line = max(1, int(request["line"]))
        column = max(1, int(request.get("column", 1)))
        command = [
            "synctex", "view", "-i", f"{line}:{column}:{source}",
            "-o", str(self.server.pdf),
        ]
        result = subprocess.run(command, capture_output=True, text=True, timeout=4)
        fields = synctex_fields(result.stdout)
        if result.returncode or "Page" not in fields:
            return self.json_reply(404, {"error": "No SyncTeX position found"})
        with self.server.state_lock:
            self.server.focus_id += 1
            self.server.focus = {
                "id": self.server.focus_id,
                "page": int(fields["Page"]),
                "x": float(fields.get("x", 0)),
                "y": float(fields.get("y", 0)),
            }
            focus = self.server.focus
        return self.json_reply(200, focus)

    def inverse(self, request):
        page = max(1, int(request["page"]))
        x = float(request["x"])
        y = float(request["y"])
        output = f"{page}:{x:.2f}:{y:.2f}:{self.server.pdf}"
        result = subprocess.run(
            ["synctex", "edit", "-o", output],
            capture_output=True, text=True, timeout=4,
        )
        fields = synctex_fields(result.stdout)
        if result.returncode or "Input" not in fields or "Line" not in fields:
            return self.json_reply(404, {"error": "No source position found"})

        source = str((self.server.pdf.parent / fields["Input"]).resolve())
        line = max(1, int(fields["Line"]))
        column = max(1, int(fields.get("Column", "1")))
        expression = (
            'luaeval("require(\'n.latex.preview\').inverse(_A)", '
            f"[{vim_string(source)}, {line}, {column}])"
        )
        response = subprocess.run(
            ["nvim", "--server", self.server.editor, "--remote-expr", expression],
            capture_output=True, text=True, timeout=4,
        )
        if response.returncode:
            return self.json_reply(502, {"error": response.stderr.strip()})
        return self.json_reply(200, {"source": source, "line": line, "column": column})


def stop_when_editor_exits(server):
    while True:
        time.sleep(2)
        try:
            os.kill(server.parent_pid, 0)
        except ProcessLookupError:
            server.shutdown()
            return


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pdf", required=True)
    parser.add_argument("--editor", required=True)
    parser.add_argument("--parent-pid", required=True, type=int)
    parser.add_argument("--port-file", required=True)
    parser.add_argument("--fallback-port", type=int, default=8765)
    args = parser.parse_args()

    try:
        server = PreviewServer(args.pdf, args.editor, args.parent_pid, 0)
    except OSError:
        try:
            server = PreviewServer(args.pdf, args.editor, args.parent_pid, args.fallback_port)
        except OSError as error:
            parser.exit(1, f"Could not bind a localhost preview port: {error}\n")

    port_file = Path(args.port_file)
    temporary_port_file = port_file.with_name(port_file.name + ".tmp")
    try:
        temporary_port_file.write_text(f"{server.server_port}\n", encoding="ascii")
        temporary_port_file.replace(port_file)
    except OSError as error:
        server.server_close()
        parser.exit(1, f"Could not publish the preview port: {error}\n")
    threading.Thread(target=stop_when_editor_exits, args=(server,), daemon=True).start()
    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        server.server_close()
        port_file.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
