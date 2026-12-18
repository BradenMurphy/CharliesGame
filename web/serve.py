"""
Serves Charlie's Game (the Unity web build in this folder) so you can play it in a browser.

    python serve.py            -> http://localhost:8000
    python serve.py 8080       -> on another port

Other devices on your home network (a tablet, another PC) can open the "On your network" address
it prints. Press Ctrl+C to stop.
"""
import http.server
import os
import socket
import socketserver
import sys
import threading
import webbrowser

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
HERE = os.path.dirname(os.path.abspath(__file__))


class Handler(http.server.SimpleHTTPRequestHandler):
    # Unity web builds need the right file types
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "application/javascript",
        ".data": "application/octet-stream",
        ".unityweb": "application/octet-stream",
        ".json": "application/json",
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=HERE, **kwargs)

    def end_headers(self):
        path = self.path.split("?")[0]
        # if the build was made compressed, tell the browser how to unpack it
        if path.endswith(".br"):
            self.send_header("Content-Encoding", "br")
        elif path.endswith(".gz"):
            self.send_header("Content-Encoding", "gzip")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def guess_type(self, path):
        # foo.wasm.br / foo.js.gz -> the type of the file inside
        for ext in (".br", ".gz"):
            if path.endswith(ext):
                return super().guess_type(path[: -len(ext)])
        return super().guess_type(path)

    def log_message(self, fmt, *args):
        pass  # keep the window quiet


def lan_ip():
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except OSError:
        return None


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


if __name__ == "__main__":
    if not os.path.exists(os.path.join(HERE, "index.html")):
        print("There's no web build in this folder yet (index.html is missing).")
        print("In Unity use the menu Charlie > Build for Web, then run this again.")
        input("Press Enter to close...")
        sys.exit(1)
    with Server(("0.0.0.0", PORT), Handler) as httpd:
        url = f"http://localhost:{PORT}"
        print("Charlie's Game is running!")
        print(f"  On this computer:  {url}")
        ip = lan_ip()
        if ip:
            print(f"  On your network:   http://{ip}:{PORT}")
        print("Press Ctrl+C to stop.")
        threading.Timer(1.0, lambda: webbrowser.open(url)).start()
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("Stopped.")
