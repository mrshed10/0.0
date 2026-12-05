"""اختبارات تكامل لبرنامج الكمبيوتر: تشغّل الخادم على منفذ عشوائي وتستدعي الـ API كما يفعل الهاتف."""
import hashlib
import http.client
import json
import socket
import sys
import tempfile
import threading
import time
import unittest
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import lanlink_server as srv  # noqa: E402


class ServerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.httpd, self.state = srv.build_server(0, Path(self.tmp.name), "PC-Test", host="127.0.0.1")
        self.port = self.state.port
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.tmp.cleanup()

    def req(self, method, path, body=None, token=None, headers=None, raw=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        h = dict(headers or {})
        if path.startswith("/local/") and "X-Dashboard-Key" not in h:
            h["X-Dashboard-Key"] = self.state.dashboard_key
        if token:
            h["Authorization"] = f"Bearer {token}"
        data = raw
        if body is not None:
            data = json.dumps(body).encode()
            h["Content-Type"] = "application/json"
        conn.request(method, path, body=data, headers=h)
        r = conn.getresponse()
        payload = json.loads(r.read().decode() or "{}")
        conn.close()
        return r.status, payload

    def pair(self):
        status, data = self.req("POST", "/api/pair", {"code": self.state.pair_code, "deviceName": "Pixel"})
        self.assertEqual(status, 200)
        return data["token"]

    def test_info_is_public(self):
        status, data = self.req("GET", "/api/info")
        self.assertEqual(status, 200)
        self.assertEqual(data["app"], "lanlink")
        self.assertEqual(data["name"], "PC-Test")

    def test_wrong_pair_code_and_unauthorized(self):
        status, data = self.req("POST", "/api/pair", {"code": "000000x", "deviceName": "x"})
        self.assertEqual(status, 403)
        self.assertEqual(data["error"]["code"], "BAD_PAIR_CODE")
        status, data = self.req("GET", "/api/ping", token="nope")
        self.assertEqual(status, 401)
        self.assertEqual(data["error"]["code"], "UNAUTHORIZED")

    def test_ping_updates_status(self):
        token = self.pair()
        self.assertEqual(self.state.snapshot()["overall"], "disconnected")
        status, _ = self.req("GET", "/api/ping", token=token, headers={"X-Client-Latency-Ms": "12.5"})
        self.assertEqual(status, 200)
        snap = self.state.snapshot()
        self.assertEqual(snap["overall"], "connected")
        self.assertEqual(snap["devices"][0]["latencyMs"], 12.5)
        # محاكاة مرور الوقت
        dev_id = snap["devices"][0]["id"]
        self.state.live[dev_id]["last_seen"] -= 10
        self.assertEqual(self.state.snapshot()["overall"], "retrying")
        self.state.live[dev_id]["last_seen"] -= 60
        self.assertEqual(self.state.snapshot()["overall"], "disconnected")

    def test_message_and_command(self):
        token = self.pair()
        status, _ = self.req("POST", "/api/messages", {"text": "مرحبا"}, token=token)
        self.assertEqual(status, 200)
        self.assertTrue(any(e["kind"] == "message" and e["text"] == "مرحبا" for e in self.state.events))
        status, data = self.req("POST", "/api/commands", {"command": "system_info"}, token=token)
        self.assertEqual(status, 200)
        self.assertIn("hostname", data["result"])
        status, data = self.req("POST", "/api/commands", {"command": "rm -rf /"}, token=token)
        self.assertEqual(status, 400)
        self.assertEqual(data["error"]["code"], "UNKNOWN_COMMAND")
        status, data = self.req("POST", "/api/commands", {"command": "open_url", "args": {"url": "file:///etc"}}, token=token)
        self.assertEqual(status, 400)

    def test_file_upload_with_checksum_and_unique_names(self):
        token = self.pair()
        content = "ملف تجريبي".encode() * 1000
        sha = hashlib.sha256(content).hexdigest()
        hdr = {"X-File-Name": urllib.parse.quote("../تقرير.txt"), "X-Content-SHA256": sha,
               "Content-Type": "application/octet-stream"}
        status, data = self.req("PUT", "/api/files", token=token, headers=hdr, raw=content)
        self.assertEqual(status, 200, data)
        self.assertEqual(data["savedAs"], "تقرير.txt")
        self.assertEqual((self.state.files_dir / "تقرير.txt").read_bytes(), content)
        status, data = self.req("PUT", "/api/files", token=token, headers=hdr, raw=content)
        self.assertEqual(data["savedAs"], "تقرير (1).txt")
        bad = dict(hdr, **{"X-Content-SHA256": "0" * 64})
        status, data = self.req("PUT", "/api/files", token=token, headers=bad, raw=content)
        self.assertEqual(status, 422)
        self.assertFalse(list(self.state.files_dir.glob("*.part")))

    def test_inbox_long_poll(self):
        token = self.pair()
        status, data = self.req("GET", "/api/inbox?since=0&wait=0", token=token)
        self.assertEqual(data["messages"], [])
        threading.Timer(0.3, lambda: self.state.push_to_phone("من الكمبيوتر")).start()
        t0 = time.time()
        status, data = self.req("GET", "/api/inbox?since=0&wait=5", token=token)
        self.assertLess(time.time() - t0, 3)
        self.assertEqual(data["messages"][0]["text"], "من الكمبيوتر")
        last = data["latestId"]
        status, data = self.req("GET", f"/api/inbox?since={last}&wait=0", token=token)
        self.assertEqual(data["messages"], [])

    def test_revoke_and_persistence(self):
        token = self.pair()
        dev_id = next(iter(self.state.devices.values()))["id"]
        cfg = json.loads((Path(self.tmp.name) / "config.json").read_text("utf-8"))
        self.assertIn(token, cfg["devices"])
        status, _ = self.req("POST", "/local/revoke", {"id": dev_id})
        self.assertEqual(status, 200)
        status, _ = self.req("GET", "/api/ping", token=token)
        self.assertEqual(status, 401)

    def test_dashboard_and_errors(self):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        conn.request("GET", "/")                     # بدون مفتاح: مرفوض
        r = conn.getresponse()
        r.read()
        self.assertEqual(r.status, 403)
        conn.request("GET", f"/?k={self.state.dashboard_key}")
        r = conn.getresponse()
        self.assertEqual(r.status, 200)
        self.assertIn("LanLink", r.read().decode())
        cookie = r.getheader("Set-Cookie").split(";")[0]
        conn.request("GET", "/local/state", headers={"Cookie": cookie})   # الكوكي يكفي بعدها
        r = conn.getresponse()
        self.assertEqual(r.status, 200)
        r.read()
        conn.close()
        status, data = self.req("GET", "/local/state", headers={"X-Dashboard-Key": "wrong"})
        self.assertEqual(data["error"]["code"], "DASHBOARD_KEY")
        status, data = self.req("GET", "/nope")
        self.assertEqual(status, 404)
        status, data = self.req("GET", "/api/messages")
        self.assertEqual(status, 405)
        status, data = self.req("POST", "/api/pair", raw=b"{bad", headers={"Content-Type": "application/json"})
        self.assertEqual(data["error"]["code"], "BAD_JSON")
        self.assertEqual(self.state.snapshot()["pairCode"], self.state.pair_code)

    def test_discovery_reply(self):
        responder = srv.DiscoveryResponder(self.state, port=0)
        # اربط على منفذ عشوائي يدوياً لتفادي تعارض المنافذ
        responder.port = _free_udp_port()
        responder.start()
        time.sleep(0.2)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.settimeout(2)
            s.sendto(srv.DISCOVERY_MAGIC, ("127.0.0.1", responder.port))
            data, _ = s.recvfrom(1024)
        reply = json.loads(data)
        self.assertEqual(reply["port"], self.port)
        self.assertEqual(reply["name"], "PC-Test")
        responder.sock.close()

    def test_safe_filename(self):
        self.assertEqual(srv.safe_filename("..%2F..%2Fetc%2Fpasswd"), "passwd")
        self.assertEqual(srv.safe_filename('a<b>:c?.txt'), "a_b__c_.txt")
        self.assertEqual(srv.safe_filename(""), "file")


class ServerV11Test(ServerTest):
    """ميزات الإصدار 1.1: معرّف الخادم، رابط QR، النقل عبر USB/البلوتوث، التشخيص."""

    def test_info_has_id_and_addresses(self):
        status, data = self.req("GET", "/api/info")
        self.assertEqual(data["id"], self.state.server_id)
        self.assertEqual(data["port"], self.port)
        self.assertIsInstance(data["addresses"], list)

    def test_server_id_and_key_persist(self):
        cfg = json.loads((Path(self.tmp.name) / "config.json").read_text("utf-8"))
        self.assertEqual(cfg["server_id"], self.state.server_id)
        self.assertEqual(cfg["dashboard_key"], self.state.dashboard_key)

    def test_pair_uri_and_qr(self):
        self.state.net = {"interfaces": [
            {"ip": "192.168.9.15", "kind": "wifi", "recommended": True},
            {"ip": "192.168.137.1", "kind": "hotspot", "recommended": False},
            {"ip": "172.25.80.1", "kind": "virtual", "recommended": False}], "excluded": []}
        uri = self.state.pair_uri()
        q = urllib.parse.parse_qs(urllib.parse.urlparse(uri).query)
        self.assertTrue(uri.startswith("lanlink://pair?"))
        self.assertEqual(q["h"], ["192.168.9.15"])
        self.assertEqual(q["c"], [self.state.pair_code])
        self.assertEqual(q["alt"], ["192.168.137.1"])          # الافتراضي لا يُرسل للهاتف
        self.state.select_ip("192.168.137.1")
        self.assertIn("h=192.168.137.1", self.state.pair_uri())
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        conn.request("GET", "/local/qr.svg", headers={"X-Dashboard-Key": self.state.dashboard_key})
        r = conn.getresponse()
        self.assertEqual(r.status, 200)
        self.assertTrue(r.read().startswith(b"<svg"))
        conn.close()
        status, data = self.req("POST", "/local/select-ip", {"ip": "8.8.8.8"})
        self.assertEqual(status, 400)

    def test_transport_labels(self):
        token = self.pair()
        self.req("GET", "/api/ping", token=token)
        self.assertEqual(self.state.snapshot()["devices"][0]["transport"], "usb")   # 127.0.0.1 بدون ترويسة
        self.req("GET", "/api/ping", token=token, headers={"X-LanLink-Via": "bluetooth"})
        dev = self.state.snapshot()["devices"][0]
        self.assertEqual(dev["transport"], "bluetooth")
        self.assertEqual(dev["address"], "البلوتوث")

    def test_bluetooth_frames_end_to_end(self):
        """إطارات البلوتوث عبر زوج مقابس (بديل عن قناة RFCOMM الحقيقية)."""
        import base64
        from bt_bridge import FrameServer
        token = self.pair()
        a, b = socket.socketpair()
        srv = FrameServer(self.port)

        def rd(n):
            d = b.recv(n)
            return d if d else None
        threading.Thread(target=srv.serve, args=(rd, b.sendall), daemon=True).start()
        f = a.makefile("rwb")

        def call(i, m, p, body=b"", headers=None):
            frame = {"i": i, "m": m, "p": p, "h": {"Authorization": f"Bearer {token}", **(headers or {})},
                     "b": base64.b64encode(body).decode()}
            f.write((json.dumps(frame) + "\n").encode())
            f.flush()
            resp = json.loads(f.readline())
            self.assertEqual(resp["i"], i)
            return resp["s"], json.loads(base64.b64decode(resp["b"]) or b"{}")

        f.write(b"garbage from an old connection\n{\"t\":\"ping\"}\n")
        f.flush()
        self.assertEqual(json.loads(f.readline()), {"t": "pong"})
        s, d = call(1, "GET", "/api/ping")
        self.assertEqual(s, 200)
        s, d = call(2, "POST", "/api/messages", json.dumps({"text": "عبر البلوتوث"}).encode(),
                    {"Content-Type": "application/json"})
        self.assertEqual(s, 200)
        s, d = call(3, "PUT", "/api/files", b"x" * 5000, {"X-File-Name": "bt.bin"})
        self.assertEqual((s, d["size"]), (200, 5000))
        s, d = call(4, "GET", "/local/state")                  # اللوحة ممنوعة عبر الجسر
        self.assertEqual(s, 403)
        self.assertEqual(self.state.snapshot()["devices"][0]["transport"], "bluetooth")
        a.close()
        b.close()

    def test_discovery_without_tcp_hint(self):
        self.state.note_discovery("192.168.9.33")
        hints = " ".join(self.state.hints())
        self.assertIn("192.168.9.33", hints)
        self.state.discovery_hits["192.168.9.33"] -= 10
        self.state.note_tcp("192.168.9.33")
        self.assertNotIn("192.168.9.33", " ".join(self.state.hints()))


def _free_udp_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


if __name__ == "__main__":
    unittest.main()
