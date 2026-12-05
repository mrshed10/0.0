"""اختبارات الوحدات النقية: ترتيب عناوين الشبكة، جدار الحماية، adb، رمز QR."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import firewall  # noqa: E402
import netinfo  # noqa: E402
import qrgen  # noqa: E402
from netinfo import RawIface  # noqa: E402
from usb_adb import parse_devices  # noqa: E402

# ناتج حقيقي الشكل من PowerShell على لابتوب ويندوز فيه WSL و VirtualBox ونقطة اتصال وكابل غير موصول
WINDOWS_JSON = """[
 {"name":"vEthernet (WSL)","ip":"172.25.80.1","prefix":20,"description":"Hyper-V Virtual Ethernet Adapter","status":"Up","hardware":false,"gateway":""},
 {"name":"VirtualBox Host-Only Network","ip":"192.168.56.1","prefix":24,"description":"VirtualBox Host-Only Ethernet Adapter","status":"Up","hardware":false,"gateway":""},
 {"name":"Wi-Fi","ip":"192.168.9.15","prefix":24,"description":"Intel(R) Wi-Fi 6 AX201 160MHz","status":"Up","hardware":true,"gateway":"192.168.9.1"},
 {"name":"Ethernet","ip":"169.254.12.7","prefix":16,"description":"Realtek PCIe GbE Family Controller","status":"Disconnected","hardware":true,"gateway":""},
 {"name":"Local Area Connection* 10","ip":"192.168.137.1","prefix":24,"description":"Microsoft Wi-Fi Direct Virtual Adapter #2","status":"Up","hardware":false,"gateway":""},
 {"name":"Loopback Pseudo-Interface 1","ip":"127.0.0.1","prefix":8,"description":"","status":"","hardware":null,"gateway":""},
 {"name":"NordLynx","ip":"10.5.0.2","prefix":32,"description":"NordLynx Tunnel (WireGuard)","status":"Up","hardware":false,"gateway":"0.0.0.0"}
]"""


class NetInfoTest(unittest.TestCase):
    def test_windows_ranking_picks_real_wifi(self):
        raws = netinfo.parse_windows_json(WINDOWS_JSON)
        good, excluded = netinfo.rank_interfaces(raws, default_route_ip="10.5.0.2")   # حتى لو VPN هو المسار الافتراضي
        ips = [i.ip for i in good]
        self.assertEqual(ips[0], "192.168.9.15")
        self.assertTrue(good[0].recommended)
        self.assertEqual(sum(i.recommended for i in good), 1)
        self.assertNotIn("127.0.0.1", ips)
        self.assertNotIn("169.254.12.7", ips)
        self.assertIn("169.254.12.7", [e.ip for e in excluded])
        kinds = {i.ip: i.kind for i in good}
        self.assertEqual(kinds["172.25.80.1"], "virtual")
        self.assertEqual(kinds["192.168.56.1"], "virtual")
        self.assertEqual(kinds["192.168.137.1"], "hotspot")
        self.assertEqual(kinds["10.5.0.2"], "vpn")
        self.assertLess(ips.index("192.168.137.1"), ips.index("172.25.80.1"))   # نقطة الاتصال قبل الافتراضي

    def test_single_object_json(self):
        raws = netinfo.parse_windows_json('{"name":"Wi-Fi","ip":"10.0.0.5","prefix":24,"status":"Up","gateway":"10.0.0.1"}')
        good, _ = netinfo.rank_interfaces(raws, None)
        self.assertEqual(good[0].ip, "10.0.0.5")

    def test_linux_names(self):
        raws = [RawIface("docker0", "172.17.0.1", 16, "virtual", hardware=False),
                RawIface("wlp2s0", "192.168.1.40", 24, gateway="192.168.1.1", wireless=True),
                RawIface("lo", "127.0.0.1", 8)]
        good, _ = netinfo.rank_interfaces(raws, "192.168.1.40")
        self.assertEqual([i.ip for i in good], ["192.168.1.40", "172.17.0.1"])
        self.assertEqual(good[0].kind, "wifi")

    def test_ifconfig(self):
        text = ("lo0: flags=8049<UP> mtu 16384\n\tinet 127.0.0.1 netmask 0xff000000\n"
                "en0: flags=8863<UP> mtu 1500\n\tinet 192.168.1.23 netmask 0xffffff00 broadcast 192.168.1.255\n\tstatus: active\n"
                "bridge100: flags=8863<UP> mtu 1500\n\tinet 192.168.64.1 netmask 0xffffff00\n\tstatus: active\n")
        good, _ = netinfo.rank_interfaces(netinfo.parse_ifconfig(text, "en0", "192.168.1.1"), "192.168.1.23")
        self.assertEqual(good[0].ip, "192.168.1.23")
        self.assertEqual(good[0].prefix, 24)
        self.assertEqual({i.ip: i.kind for i in good}["192.168.64.1"], "virtual")

    def test_live_scan_runs(self):
        result = netinfo.scan()
        self.assertIn("interfaces", result)
        for i in result["interfaces"]:
            self.assertFalse(i["ip"].startswith(("127.", "169.254.")))


class FirewallTest(unittest.TestCase):
    def test_interpret(self):
        good = firewall.interpret({"tcp": True, "udp": True, "blockRules": 0, "profiles": [], "enabledProfiles": ["Private"]})
        self.assertTrue(good["ok"])
        bad = firewall.interpret({"tcp": False, "udp": True, "blockRules": 2,
                                  "profiles": {"alias": "Wi-Fi", "category": "Public"},
                                  "enabledProfiles": ["Public"]})
        self.assertFalse(bad["ok"])
        self.assertEqual(bad["publicNetworks"], ["Wi-Fi"])
        self.assertTrue(any("حظر" in p for p in bad["problems"]))

    def test_scripts_quote_paths(self):
        s = firewall.fix_script(r"C:\Users\O'Neil\LanLink.exe", 8765, 8766)
        self.assertIn("'C:\\Users\\O''Neil\\LanLink.exe'", s)
        self.assertIn("-LocalPort 8765 -RemoteAddress LocalSubnet", s)


class AdbTest(unittest.TestCase):
    def test_parse_devices(self):
        out = ("* daemon not running; starting now at tcp:5037\n* daemon started successfully\n"
               "List of devices attached\n"
               "R58M1234ABC            device usb:1-1 product:o1sxeea model:SM_G991B device:o1s transport_id:1\n"
               "emulator-5554          unauthorized transport_id:2\n\n")
        d = parse_devices(out)
        self.assertEqual(len(d), 2)
        self.assertEqual(d[0], {"serial": "R58M1234ABC", "state": "device", "model": "SM G991B"})
        self.assertEqual(d[1]["state"], "unauthorized")


class QrTest(unittest.TestCase):
    def test_structure(self):
        m = qrgen.encode("lanlink://pair?v=1&h=192.168.9.15&p=8765&c=123456&id=abcdef123456")
        n = len(m)
        self.assertEqual((n - 17) % 4, 0)
        for r0, c0 in ((0, 0), (0, n - 7), (n - 7, 0)):       # مربعات التحديد الثلاثة
            self.assertTrue(all(m[r0][c0 + i] for i in range(7)))
            self.assertTrue(m[r0 + 3][c0 + 3])
            self.assertFalse(m[r0 + 1][c0 + 1])
        self.assertTrue(m[n - 8][8])                            # الوحدة الداكنة
        self.assertTrue(qrgen.to_svg("x").startswith("<svg"))

    def test_too_long(self):
        with self.assertRaises(ValueError):
            qrgen.encode("x" * 300)


if __name__ == "__main__":
    unittest.main()
