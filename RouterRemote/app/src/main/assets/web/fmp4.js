// Minimal H.264 → fragmented MP4 muxer for Media Source Extensions (fallback when WebCodecs is
// unavailable, e.g. plain-HTTP pages or older Safari). One video track, one sample per fragment.
'use strict';
const Fmp4 = (() => {
  const enc = new TextEncoder();
  const str = (s) => enc.encode(s);
  const u8 = (a) => Uint8Array.from(a);
  const u16 = (n) => u8([(n >> 8) & 255, n & 255]);
  const u32 = (n) => u8([(n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255]);
  const u64 = (n) => { const hi = Math.floor(n / 4294967296); return concat(u32(hi), u32(n >>> 0)); };
  const zeros = (n) => new Uint8Array(n);

  function concat(...parts) {
    let len = 0;
    for (const p of parts) len += p.length;
    const out = new Uint8Array(len);
    let o = 0;
    for (const p of parts) { out.set(p, o); o += p.length; }
    return out;
  }

  function box(type, ...payload) {
    const body = concat(...payload);
    const out = new Uint8Array(8 + body.length);
    out.set(u32(out.length), 0);
    out.set(str(type), 4);
    out.set(body, 8);
    return out;
  }

  const MATRIX = concat(u32(0x00010000), u32(0), u32(0), u32(0), u32(0x00010000), u32(0), u32(0), u32(0), u32(0x40000000));

  /** Splits an Annex-B buffer into NAL units (without start codes). */
  function splitNals(b) {
    const nals = [];
    let i = 0, start = -1;
    const n = b.length;
    while (i + 2 < n) {
      if (b[i] === 0 && b[i + 1] === 0 && (b[i + 2] === 1 || (b[i + 2] === 0 && i + 3 < n && b[i + 3] === 1))) {
        const sc = b[i + 2] === 1 ? 3 : 4;
        if (start >= 0) nals.push(b.subarray(start, i));
        start = i + sc;
        i += sc;
      } else i++;
    }
    if (start >= 0 && start < n) nals.push(b.subarray(start));
    return nals;
  }

  function parameterSets(annexb) {
    let sps = null, pps = null;
    for (const nal of splitNals(annexb)) {
      const t = nal[0] & 0x1f;
      if (t === 7 && !sps) sps = nal;
      else if (t === 8 && !pps) pps = nal;
    }
    return { sps, pps };
  }

  const hex2 = (v) => v.toString(16).padStart(2, '0').toUpperCase();
  function codecString(sps) {
    return 'avc1.' + hex2(sps[1]) + hex2(sps[2]) + hex2(sps[3]);
  }

  /** Width/height from the SPS (exp-Golomb parsing incl. cropping). */
  function spsSize(sps) {
    // Strip emulation-prevention bytes.
    const raw = [];
    for (let i = 1; i < sps.length; i++) {
      if (i + 2 < sps.length && sps[i] === 0 && sps[i + 1] === 0 && sps[i + 2] === 3) { raw.push(0, 0); i += 2; continue; }
      raw.push(sps[i]);
    }
    let bit = 0;
    const rb = () => { const v = (raw[bit >> 3] >> (7 - (bit & 7))) & 1; bit++; return v; };
    const rbits = (n) => { let v = 0; for (let i = 0; i < n; i++) v = (v << 1) | rb(); return v; };
    const ue = () => { let z = 0; while (rb() === 0 && z < 32) z++; return (1 << z) - 1 + rbits(z); };
    const se = () => { const v = ue(); return v & 1 ? (v + 1) >> 1 : -(v >> 1); };
    const profile = rbits(8); rbits(16); ue();
    let chroma = 1;
    if ([100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135].includes(profile)) {
      chroma = ue();
      if (chroma === 3) rb();
      ue(); ue(); rb();
      if (rb()) {
        for (let i = 0; i < (chroma !== 3 ? 8 : 12); i++) {
          if (rb()) { let last = 8, next = 8; const size = i < 6 ? 16 : 64; for (let j = 0; j < size; j++) { if (next !== 0) next = (last + se() + 256) % 256; last = next === 0 ? last : next; } }
        }
      }
    }
    ue();
    const poc = ue();
    if (poc === 0) ue();
    else if (poc === 1) { rb(); se(); se(); const c = ue(); for (let i = 0; i < c; i++) se(); }
    ue(); rb();
    const wMbs = ue() + 1, hMapUnits = ue() + 1;
    const frameMbsOnly = rb();
    if (!frameMbsOnly) rb();
    rb();
    let cl = 0, cr = 0, ct = 0, cb = 0;
    if (rb()) { cl = ue(); cr = ue(); ct = ue(); cb = ue(); }
    const cropX = chroma === 0 ? 1 : 2, cropY = (chroma === 1 ? 2 : 1) * (2 - frameMbsOnly);
    return {
      width: wMbs * 16 - (cl + cr) * cropX,
      height: (2 - frameMbsOnly) * hMapUnits * 16 - (ct + cb) * cropY,
    };
  }

  function initSegment(sps, pps, width, height, timescale) {
    const ftyp = box('ftyp', str('isom'), u32(0x200), str('isom'), str('iso2'), str('avc1'), str('mp41'));
    const mvhd = box('mvhd', u32(0), u32(0), u32(0), u32(timescale), u32(0), u32(0x00010000), u16(0x0100), zeros(10), MATRIX, zeros(24), u32(2));
    const tkhd = box('tkhd', u32(7), u32(0), u32(0), u32(1), u32(0), u32(0), zeros(8), u16(0), u16(0), u16(0), u16(0), MATRIX, u32(width << 16), u32(height << 16));
    const mdhd = box('mdhd', u32(0), u32(0), u32(0), u32(timescale), u32(0), u16(0x55c4), u16(0));
    const hdlr = box('hdlr', u32(0), u32(0), str('vide'), zeros(12), str('VideoHandler'), zeros(1));
    const vmhd = box('vmhd', u32(1), zeros(8));
    const dinf = box('dinf', box('dref', u32(0), u32(1), box('url ', u32(1))));
    const avcC = box('avcC', u8([1, sps[1], sps[2], sps[3], 0xff, 0xe1]), u16(sps.length), sps, u8([1]), u16(pps.length), pps);
    const avc1 = box('avc1', zeros(6), u16(1), zeros(16), u16(width), u16(height), u32(0x00480000), u32(0x00480000), u32(0), u16(1), zeros(32), u16(0x18), u16(0xffff), avcC);
    const stbl = box('stbl', box('stsd', u32(0), u32(1), avc1), box('stts', u32(0), u32(0)), box('stsc', u32(0), u32(0)),
      box('stsz', u32(0), u32(0), u32(0)), box('stco', u32(0), u32(0)));
    const trak = box('trak', tkhd, box('mdia', mdhd, hdlr, box('minf', vmhd, dinf, stbl)));
    const mvex = box('mvex', box('trex', u32(0), u32(1), u32(1), u32(0), u32(0), u32(0x00010000)));
    return concat(ftyp, box('moov', mvhd, trak, mvex));
  }

  /** Annex-B access unit → AVCC (4-byte lengths), dropping SPS/PPS/AUD. */
  function toAvcc(annexb) {
    const nals = splitNals(annexb).filter((n) => { const t = n[0] & 0x1f; return t !== 7 && t !== 8 && t !== 9; });
    let len = 0;
    for (const n of nals) len += 4 + n.length;
    const out = new Uint8Array(len);
    let o = 0;
    for (const n of nals) { out.set(u32(n.length), o); out.set(n, o + 4); o += 4 + n.length; }
    return out;
  }

  function mediaSegment(seq, decodeTime, duration, avcc, key) {
    const flags = key ? 0x02000000 : 0x01010000;
    // moof = 8 + mfhd(16) + traf(8 + tfhd 16 + tfdt 20 + trun 32) = 100 → data starts at 100 + 8 (mdat header)
    const trun = box('trun', u32(0x00000701), u32(1), u32(108), u32(duration), u32(avcc.length), u32(flags));
    const traf = box('traf', box('tfhd', u32(0x00020000), u32(1)), box('tfdt', u32(0x01000000), u64(decodeTime)), trun);
    const moof = box('moof', box('mfhd', u32(0), u32(seq)), traf);
    return concat(moof, box('mdat', avcc));
  }

  return { splitNals, parameterSets, codecString, spsSize, initSegment, toAvcc, mediaSegment, concat };
})();
if (typeof module !== 'undefined') module.exports = Fmp4;
