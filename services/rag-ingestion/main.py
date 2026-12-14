import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def send_json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/healthz":
            self.send_json(200, {"status": "ok"})
            return
        if self.path == "/api/v1/status":
            self.send_json(
                200,
                {
                    "service": "rag-ingestion",
                    "status": "ok",
                    "neo4j": os.getenv("NEO4J_URI", "not-configured"),
                    "postgres": os.getenv("POSTGRES_HOST", "not-configured"),
                    "redis": os.getenv("REDIS_HOST", "not-configured"),
                    "ollama": os.getenv("OLLAMA_HOST", "not-configured"),
                    "phase": "development-on-premises",
                },
            )
            return
        self.send_json(404, {"error": "not found"})

    def log_message(self, format_string, *args):
        print("%s - %s" % (self.address_string(), format_string % args), flush=True)


port = int(os.getenv("PORT", "8081"))
print("rag-ingestion listening on :%d" % port, flush=True)
HTTPServer(("0.0.0.0", port), Handler).serve_forever()
