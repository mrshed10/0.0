"""
مولّد رمز QR مكتفٍ ذاتياً (بدون مكتبات): وضع البايت، مستوى تصحيح M، الإصدارات 1–10
(حتى 213 بايت — أكثر من كافٍ لرابط الاقتران). الناتج SVG.
"""
from __future__ import annotations

# (عدد بايتات التصحيح لكل كتلة، [(عدد الكتل، بايتات البيانات لكل كتلة), ...]) — مستوى M
_EC_M = {
    1: (10, [(1, 16)]), 2: (16, [(1, 28)]), 3: (26, [(1, 44)]), 4: (18, [(2, 32)]),
    5: (24, [(2, 43)]), 6: (16, [(4, 27)]), 7: (18, [(4, 31)]), 8: (22, [(2, 38), (2, 39)]),
    9: (22, [(3, 36), (2, 37)]), 10: (26, [(4, 43), (1, 44)]),
}
_ALIGN = {1: [], 2: [6, 18], 3: [6, 22], 4: [6, 26], 5: [6, 30], 6: [6, 34],
          7: [6, 22, 38], 8: [6, 24, 42], 9: [6, 26, 46], 10: [6, 28, 50]}
_REMAINDER = {1: 0, 2: 7, 3: 7, 4: 7, 5: 7, 6: 7, 7: 0, 8: 0, 9: 0, 10: 0}

# ---------------------------------------------------------------- Reed–Solomon على GF(256)
_EXP = [0] * 512
_LOG = [0] * 256
_x = 1
for _i in range(255):
    _EXP[_i] = _x
    _LOG[_x] = _i
    _x <<= 1
    if _x & 0x100:
        _x ^= 0x11D
for _i in range(255, 512):
    _EXP[_i] = _EXP[_i - 255]


def _gmul(a: int, b: int) -> int:
    return 0 if a == 0 or b == 0 else _EXP[_LOG[a] + _LOG[b]]


def _rs_generator(degree: int) -> list[int]:
    g = [1]
    for i in range(degree):
        g = [a ^ _gmul(b, _EXP[i]) for a, b in zip(g + [0], [0] + g)]
    return g


def _rs_remainder(data: list[int], degree: int) -> list[int]:
    gen = _rs_generator(degree)
    res = list(data) + [0] * degree
    for i in range(len(data)):
        coef = res[i]
        if coef:
            for j in range(1, len(gen)):
                res[i + j] ^= _gmul(gen[j], coef)
    return res[len(data):]


# ---------------------------------------------------------------- الترميز

def _data_capacity(v: int) -> int:
    return sum(n * size for n, size in _EC_M[v][1])


def _choose_version(nbytes: int) -> int:
    for v in range(1, 11):
        count_bits = 8 if v < 10 else 16
        if 4 + count_bits + 8 * nbytes <= _data_capacity(v) * 8:
            return v
    raise ValueError("النص أطول من سعة رمز QR المدعومة (213 بايت)")


def _codewords(data: bytes, v: int) -> list[int]:
    bits: list[int] = []

    def put(value: int, length: int) -> None:
        bits.extend((value >> (length - 1 - i)) & 1 for i in range(length))

    put(0b0100, 4)                                   # وضع البايت
    put(len(data), 8 if v < 10 else 16)
    for b in data:
        put(b, 8)
    cap = _data_capacity(v) * 8
    put(0, min(4, cap - len(bits)))                   # المُنهي
    bits.extend([0] * (-len(bits) % 8))
    words = [int("".join(map(str, bits[i:i + 8])), 2) for i in range(0, len(bits), 8)]
    pad = 0xEC
    while len(words) < cap // 8:
        words.append(pad)
        pad ^= 0xEC ^ 0x11

    ec_len, groups = _EC_M[v]
    blocks, ecs, pos = [], [], 0
    for count, size in groups:
        for _ in range(count):
            blk = words[pos:pos + size]
            pos += size
            blocks.append(blk)
            ecs.append(_rs_remainder(blk, ec_len))
    out = []
    for i in range(max(len(b) for b in blocks)):
        out.extend(b[i] for b in blocks if i < len(b))
    for i in range(ec_len):
        out.extend(e[i] for e in ecs)
    return out


def _bch(value: int, poly: int, poly_bits: int) -> int:
    v = value << (poly_bits - 1)
    while v.bit_length() >= poly_bits:
        v ^= poly << (v.bit_length() - poly_bits)
    return v


_MASKS = [
    lambda r, c: (r + c) % 2 == 0,
    lambda r, c: r % 2 == 0,
    lambda r, c: c % 3 == 0,
    lambda r, c: (r + c) % 3 == 0,
    lambda r, c: (r // 2 + c // 3) % 2 == 0,
    lambda r, c: (r * c) % 2 + (r * c) % 3 == 0,
    lambda r, c: ((r * c) % 2 + (r * c) % 3) % 2 == 0,
    lambda r, c: ((r + c) % 2 + (r * c) % 3) % 2 == 0,
]


class _Matrix:
    def __init__(self, v: int):
        self.v = v
        self.n = 17 + 4 * v
        self.m = [[False] * self.n for _ in range(self.n)]
        self.fn = [[False] * self.n for _ in range(self.n)]   # وحدات وظيفية لا تُقنَّع

    def set(self, r: int, c: int, dark: bool) -> None:
        self.m[r][c] = dark
        self.fn[r][c] = True

    def draw_function_patterns(self) -> None:
        n = self.n
        for i in range(n):                                   # خطوط التوقيت
            self.set(6, i, i % 2 == 0)
            self.set(i, 6, i % 2 == 0)
        for r0, c0 in ((0, 0), (0, n - 7), (n - 7, 0)):      # مربعات تحديد الموقع + الفاصل
            for dr in range(-1, 8):
                for dc in range(-1, 8):
                    r, c = r0 + dr, c0 + dc
                    if 0 <= r < n and 0 <= c < n:
                        d = max(abs(dr - 3), abs(dc - 3))
                        self.set(r, c, d != 2 and d != 4)
        pos = _ALIGN[self.v]
        for r in pos:                                        # أنماط المحاذاة
            for c in pos:
                if (r == 6 and c == 6) or (r == 6 and c == n - 7) or (r == n - 7 and c == 6):
                    continue
                for dr in range(-2, 3):
                    for dc in range(-2, 3):
                        self.set(r + dr, c + dc, max(abs(dr), abs(dc)) != 1)
        self.draw_format(0)                                  # حجز مواقع معلومات التنسيق
        if self.v >= 7:
            bits = (self.v << 12) | _bch(self.v, 0x1F25, 13)
            for i in range(18):
                bit = (bits >> i) & 1 == 1
                a, b = n - 11 + i % 3, i // 3
                self.set(a, b, bit)
                self.set(b, a, bit)

    def draw_format(self, mask: int) -> None:
        n = self.n
        data = (0b00 << 3) | mask                             # مستوى M = 00
        bits = ((data << 10) | _bch(data, 0x537, 11)) ^ 0x5412
        get = lambda i: (bits >> i) & 1 == 1                  # noqa: E731
        for i in range(6):
            self.set(i, 8, get(i))
        self.set(7, 8, get(6))
        self.set(8, 8, get(7))
        self.set(8, 7, get(8))
        for i in range(9, 15):
            self.set(8, 14 - i, get(i))
        for i in range(8):
            self.set(8, n - 1 - i, get(i))
        for i in range(8, 15):
            self.set(n - 15 + i, 8, get(i))
        self.set(n - 8, 8, True)                              # الوحدة الداكنة الثابتة

    def place_data(self, codewords: list[int]) -> None:
        bits = [(w >> (7 - i)) & 1 for w in codewords for i in range(8)] + [0] * _REMAINDER[self.v]
        idx, n = 0, self.n
        right = n - 1
        upward = True
        while right >= 1:
            if right == 6:
                right = 5
            rows = range(n - 1, -1, -1) if upward else range(n)
            for r in rows:
                for c in (right, right - 1):
                    if not self.fn[r][c]:
                        self.m[r][c] = idx < len(bits) and bits[idx] == 1
                        idx += 1
            upward = not upward
            right -= 2

    def masked(self, mask: int) -> list[list[bool]]:
        f = _MASKS[mask]
        return [[self.m[r][c] ^ (not self.fn[r][c] and f(r, c)) for c in range(self.n)] for r in range(self.n)]


def _penalty(m: list[list[bool]]) -> int:
    n = len(m)
    score = 0
    for grid in (m, [list(col) for col in zip(*m)]):
        for row in grid:                                     # القاعدة 1: تتابع 5+ بنفس اللون
            run, prev = 0, None
            for x in row:
                if x == prev:
                    run += 1
                else:
                    if run >= 5:
                        score += run - 2
                    run, prev = 1, x
            if run >= 5:
                score += run - 2
            s = "".join("1" if x else "0" for x in row)      # القاعدة 3: نمط شبيه بمربع التحديد
            for pat in ("10111010000", "00001011101"):
                start = s.find(pat)
                while start != -1:
                    score += 40
                    start = s.find(pat, start + 1)
    for r in range(n - 1):                                   # القاعدة 2: مربعات 2×2
        for c in range(n - 1):
            if m[r][c] == m[r][c + 1] == m[r + 1][c] == m[r + 1][c + 1]:
                score += 3
    dark = sum(sum(row) for row in m)                        # القاعدة 4: نسبة الداكن
    score += abs(dark * 20 - n * n * 10) // (n * n) * 10
    return score


def encode(text: str) -> list[list[bool]]:
    data = text.encode("utf-8")
    v = _choose_version(len(data))
    mat = _Matrix(v)
    mat.draw_function_patterns()
    mat.place_data(_codewords(data, v))
    best, best_score = None, None
    for mask in range(8):
        mat.draw_format(mask)
        candidate = mat.masked(mask)
        s = _penalty(candidate)
        if best_score is None or s < best_score:
            best, best_score = candidate, s
    return best  # type: ignore[return-value]


def to_svg(text: str, scale: int = 6, border: int = 4) -> str:
    m = encode(text)
    n = len(m)
    size = (n + 2 * border) * scale
    path = "".join(f"M{(c + border) * scale},{(r + border) * scale}h{scale}v{scale}h-{scale}z"
                   for r in range(n) for c in range(n) if m[r][c])
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" '
            f'viewBox="0 0 {size} {size}" shape-rendering="crispEdges">'
            f'<rect width="100%" height="100%" fill="#fff"/><path d="{path}" fill="#000"/></svg>')
