#!/usr/bin/env python3
"""Share a read-only OpenMausBot activity summary on loopback."""
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import urlopen

SOURCE = "http://127.0.0.1:8799/api/bots?messages=0"
MAX_RESPONSE = 1024 * 1024


def model_selection(run):
    model = run.get("modelSelection") or {}
    return {"instanceId": model.get("instanceId"), "model": model.get("model")} if model else None


def is_working(run):
    return run.get("busy") and run.get("activity") == "working"


def active_bots(payload):
    for bot in payload["bots"]:
        if bot.get("hidden"):
            continue
        tasks = [task for task in bot.get("tasks") or [] if is_working(task)]
        if not tasks and not is_working(bot):
            continue
        yield {
            "id": bot["id"],
            "name": bot["name"],
            "busy": True,
            "activity": "working",
            "modelSelection": model_selection(bot),
            "tasks": [
                {"busy": True, "activity": "working", "modelSelection": model_selection(task)}
                for task in tasks
            ],
        }

class StatusHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path not in {"/", "/agy-bot-status"}:
            self.send_error(404)
            return
        try:
            with urlopen(SOURCE, timeout=2) as reply:
                if reply.geturl() != SOURCE:
                    raise ValueError("redirected")
                data = reply.read(MAX_RESPONSE + 1)
            if len(data) > MAX_RESPONSE:
                raise ValueError("oversized response")
            body = json.dumps({"bots": list(active_bots(json.loads(data)))}).encode("utf-8")
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            self.send_error(503, "OpenMausBot status unavailable")
            return

        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format, *args):
        pass


if __name__ == "__main__":
    print("OpenMausBot status relay listening on 127.0.0.1:18799", flush=True)
    with ThreadingHTTPServer(("127.0.0.1", 18799), StatusHandler) as server:
        server.serve_forever()
