# ============================================================
#  lz4hc.mojo  --  pure-Mojo LZ4 block compressor (HC-class)
#  Emits standard LZ4 block format (LZ4 block, no frame header).
#  Compiles with Mojo 1.2.0 (matches nofog.mojo style).
#
#  Public API:
#    lz4_compress_best(src: List[UInt8]) -> List[UInt8]
#    lz4_selftest() -> Bool
#  Self-test decoder (test only):
#    lz4_decode_ref(src: List[UInt8]) -> List[UInt8]
# ============================================================

from std.ffi import external_call

# ---------------- format constants ----------------
# token: high nibble = literal len (15 -> extension, 0xFF continues)
#        low  nibble = match len - 4 (15 -> extension, 0xFF continues)
# after literals: 2-byte little-endian match offset (1..65535)
# LASTLITERALS = 5 : last 5 bytes of the block must be literals
# MFLIMIT      = 12: last match must start at least 12 bytes before end
# ============================================================

# ---------------- file IO (posix, matches nofog.mojo) ----------------
def read_all(path: String) -> List[UInt8]:
    var p = path
    var cpath = p.as_c_string_span()
    var fd = external_call["open", Int32](cpath, Int32(0), Int32(0))
    var out = List[UInt8]()
    if fd < 0:
        return out^
    var chunk = List[UInt8](length=262144, fill=0)
    while True:
        var nn = external_call["read", Int64](fd, chunk.unsafe_ptr(), UInt64(262144))
        if nn <= 0:
            break
        var m = Int(nn)
        for k in range(m):
            out.append(chunk[k])
    _ = external_call["close", Int32](fd)
    return out^

# ---------------- reference decoder (self-test only) ----------------
def lz4_decode_ref(src: List[UInt8]) -> List[UInt8]:
    var dst = List[UInt8]()
    var n = len(src)
    var ip = 0
    while ip < n:
        var token = Int(src[ip])
        ip += 1
        var lit = token >> 4
        if lit == 15:
            while True:
                var bb = Int(src[ip])
                ip += 1
                lit += bb
                if bb != 255:
                    break
        for _k in range(lit):
            dst.append(src[ip])
            ip += 1
        if ip >= n:
            break
        var off = Int(src[ip]) | (Int(src[ip + 1]) << 8)
        ip += 2
        var mlen = token & 0xF
        if mlen == 15:
            while True:
                var bb2 = Int(src[ip])
                ip += 1
                mlen += bb2
                if bb2 != 255:
                    break
        mlen += 4
        var mpos = len(dst) - off
        for _k in range(mlen):
            dst.append(dst[mpos])
            mpos += 1
    return dst^

# ---------------- main compressor: optimal-parse (DP) ----------------
# Pass 1 (forward): hash-chain search -> per-position longest match (len,off)
# Pass 2 (backward): dynamic programming over encoded-byte cost
# Pass 3 (forward): emit standard LZ4 block sequences
def lz4_compress_best(src: List[UInt8]) -> List[UInt8]:
    var out = List[UInt8]()
    var n = len(src)
    if n == 0:
        return out^

    var HSIZE = 65536
    var head = List[Int](length=HSIZE, fill=-1)
    var prev = List[Int](length=n, fill=-1)

    var mflimit = n - 12
    var matchlimit = n - 5
    if mflimit < 0:
        mflimit = 0
    if matchlimit < 0:
        matchlimit = 0

    var MAXTRY = 4096
    var NICE = 128
    var MAXENUM = 64

    var sp = src.unsafe_ptr()
    var hp = head.unsafe_ptr()
    var pp = prev.unsafe_ptr()

    # ---- pass 1: longest match per position (hash chain) ----
    var B = List[Int](length=n, fill=0)
    var O = List[Int](length=n, fill=0)
    var Bp = B.unsafe_ptr()
    var Op = O.unsafe_ptr()
    var ip = 0
    while ip < mflimit:
        var v = UInt32(sp[unsafe_offset=ip]) | (UInt32(sp[unsafe_offset=ip + 1]) << 8) | (UInt32(sp[unsafe_offset=ip + 2]) << 16) | (UInt32(sp[unsafe_offset=ip + 3]) << 24)
        var hv = Int(((v * UInt32(2654435761)) >> 16) & UInt32(65535))
        var cand = hp[unsafe_offset=hv]
        pp[unsafe_offset=ip] = cand
        hp[unsafe_offset=hv] = ip
        var best = 0
        var boff = 0
        var tries = 0
        var c = cand
        while c >= 0 and tries < MAXTRY and (ip - c) <= 65535:
            if sp[unsafe_offset=c] == sp[unsafe_offset=ip]:
                if best == 0 or (c + best < n and sp[unsafe_offset=c + best] == sp[unsafe_offset=ip + best]):
                    var l = 0
                    while (ip + l) < matchlimit and sp[unsafe_offset=c + l] == sp[unsafe_offset=ip + l]:
                        l += 1
                    if l > best:
                        best = l
                        boff = ip - c
                        if l >= NICE:
                            break
            c = pp[unsafe_offset=c]
            tries += 1
        if best >= 4:
            Bp[unsafe_offset=ip] = best
            Op[unsafe_offset=ip] = boff
        ip += 1

    # ---- pass 2: backward DP, cost measured in output bytes ----
    var f = List[Int](length=n + 1, fill=0)
    var clen = List[Int](length=n, fill=0)
    var coff = List[Int](length=n, fill=0)
    var fp = f.unsafe_ptr()
    var clp = clen.unsafe_ptr()
    var cfp = coff.unsafe_ptr()
    var i = n - 1
    while i >= 0:
        var bestc = 1 + fp[unsafe_offset=i + 1]
        var bchoice = 0
        var bo = 0
        var bl = Bp[unsafe_offset=i]
        var maxend = matchlimit - i
        if bl > maxend:
            bl = maxend
        if bl >= 4:
            var off = Op[unsafe_offset=i]
            var cap = bl
            if cap > MAXENUM:
                cap = MAXENUM
            var l = 4
            while l <= cap:
                var mc = l - 4
                var e = 0
                if mc >= 15:
                    e = 1 + (mc - 15) // 255
                var cst = 3 + e + fp[unsafe_offset=i + l]
                if cst < bestc:
                    bestc = cst
                    bchoice = l
                    bo = off
                l += 1
            if bl > MAXENUM:
                var mc2 = bl - 4
                var e2 = 0
                if mc2 >= 15:
                    e2 = 1 + (mc2 - 15) // 255
                var cst2 = 3 + e2 + fp[unsafe_offset=i + bl]
                if cst2 < bestc:
                    bestc = cst2
                    bchoice = bl
                    bo = off
        fp[unsafe_offset=i] = bestc
        clp[unsafe_offset=i] = bchoice
        cfp[unsafe_offset=i] = bo
        i -= 1

    # ---- pass 3: emit standard LZ4 block sequences ----
    var anchor = 0
    var j = 0
    while j < n:
        if clp[unsafe_offset=j] >= 4:
            var mlen = clp[unsafe_offset=j]
            var litlen = j - anchor
            var mcode = mlen - 4
            var tok_hi = litlen if litlen < 15 else 15
            var tok_lo = mcode if mcode < 15 else 15
            out.append(UInt8((tok_hi << 4) | tok_lo))
            if litlen >= 15:
                var rem = litlen - 15
                while rem >= 255:
                    out.append(UInt8(255))
                    rem -= 255
                out.append(UInt8(rem))
            var kk = anchor
            while kk < j:
                out.append(sp[unsafe_offset=kk])
                kk += 1
            var off = cfp[unsafe_offset=j]
            out.append(UInt8(off & 0xFF))
            out.append(UInt8((off >> 8) & 0xFF))
            if mcode >= 15:
                var rem2 = mcode - 15
                while rem2 >= 255:
                    out.append(UInt8(255))
                    rem2 -= 255
                out.append(UInt8(rem2))
            j += mlen
            anchor = j
        else:
            j += 1

    # ---- trailing literals (>=5 by construction) ----
    var litlen2 = n - anchor
    var th = litlen2 if litlen2 < 15 else 15
    out.append(UInt8(th << 4))
    if litlen2 >= 15:
        var rem3 = litlen2 - 15
        while rem3 >= 255:
            out.append(UInt8(255))
            rem3 -= 255
        out.append(UInt8(rem3))
    var kt = anchor
    while kt < n:
        out.append(sp[unsafe_offset=kt])
        kt += 1
    return out^

# ---------------- self-test ----------------
def _lcg_next(state: Int) -> Int:
    return (state * 6364136223846793005 + 1442695040888963407) & 0x7FFFFFFFFFFFFFFF

def _eq(a: List[UInt8], b: List[UInt8]) -> Bool:
    if len(a) != len(b):
        return False
    for i in range(len(a)):
        if a[i] != b[i]:
            return False
    return True

def _roundtrip(name: String, data: List[UInt8]) -> Bool:
    var comp = lz4_compress_best(data)
    var dec = lz4_decode_ref(comp)
    if not _eq(data, dec):
        print("  FAIL", name, "orig", len(data), "comp", len(comp), "dec", len(dec))
        return False
    print("  ok", name, "orig", len(data), "comp", len(comp))
    return True

def lz4_selftest() -> Bool:
    print("== lz4hc selftest ==")
    var all_ok = True
    var sizes = List[Int]()
    sizes.append(0)
    sizes.append(1)
    sizes.append(4)
    sizes.append(5)
    sizes.append(12)
    sizes.append(13)
    sizes.append(20)
    sizes.append(100)
    sizes.append(1000)
    sizes.append(5000)
    sizes.append(20000)

    # 1) pseudo-random incompressible-ish
    for si in range(len(sizes)):
        var sz = sizes[si]
        var st = 12345 + sz
        var d = List[UInt8](length=sz, fill=0)
        for i in range(sz):
            st = _lcg_next(st)
            d[i] = UInt8(st & 0xFF)
        if not _roundtrip(String("random"), d):
            all_ok = False

    # 2) all same byte
    for si in range(len(sizes)):
        var sz = sizes[si]
        var d = List[UInt8](length=sz, fill=65)
        if not _roundtrip(String("const"), d):
            all_ok = False

    # 3) periodic pattern
    for si in range(len(sizes)):
        var sz = sizes[si]
        var d = List[UInt8](length=sz, fill=0)
        for i in range(sz):
            d[i] = UInt8(97 + (i % 7))
        if not _roundtrip(String("period"), d):
            all_ok = False

    # 4) structured: repeated text + random tail (unity-ish mix)
    for si in range(len(sizes)):
        var sz = sizes[si]
        var d = List[UInt8](length=sz, fill=0)
        var st2 = 999 + sz
        for i in range(sz):
            if (i % 64) < 32:
                d[i] = UInt8(65 + (i % 26))
            else:
                st2 = _lcg_next(st2)
                d[i] = UInt8(st2 & 0xFF)
        if not _roundtrip(String("struct"), d):
            all_ok = False

    # 5) runs of varied lengths
    for si in range(len(sizes)):
        var sz = sizes[si]
        var d = List[UInt8](length=sz, fill=0)
        var i2 = 0
        var val = 1
        while i2 < sz:
            var run = (i2 % 17) + 1
            var j = 0
            while j < run and i2 < sz:
                d[i2] = UInt8(val & 0xFF)
                i2 += 1
                j += 1
            val += 1
        if not _roundtrip(String("runs"), d):
            all_ok = False

    # 6) large blocks with match-heavy shapes (fast: long matches hit NICE)
    var big = 131072
    var dr = List[UInt8](length=big, fill=0)
    var sr = 4242
    for i in range(big):
        sr = _lcg_next(sr)
        dr[i] = UInt8(sr & 0xFF)
    if not _roundtrip(String("random-131072"), dr):
        all_ok = False
    var dc = List[UInt8](length=big, fill=90)
    if not _roundtrip(String("const-131072"), dc):
        all_ok = False
    var dp = List[UInt8](length=big, fill=0)
    for i in range(big):
        dp[i] = UInt8(97 + (i % 7))
    if not _roundtrip(String("period-131072"), dp):
        all_ok = False

    # 7) real sample: roundtrip actual plain.bin blocks (small + compressible)
    var rd = read_all(String("debug/plain.bin"))
    if len(rd) >= 131072:
        var b0 = List[UInt8]()
        var k0 = 0
        while k0 < 131072:
            b0.append(rd[k0])
            k0 += 1
        if not _roundtrip(String("plain.bin/0"), b0):
            all_ok = False
    if len(rd) >= 5 * 131072:
        var b4 = List[UInt8]()
        var k4 = 4 * 131072
        while k4 < 5 * 131072:
            b4.append(rd[k4])
            k4 += 1
        if not _roundtrip(String("plain.bin/4"), b4):
            all_ok = False
    if len(rd) > 0:
        var tailn = len(rd) - 13 * 131072
        if tailn > 0 and tailn < 131072:
            var bt = List[UInt8]()
            var kt0 = 13 * 131072
            while kt0 < len(rd):
                bt.append(rd[kt0])
                kt0 += 1
            if not _roundtrip(String("plain.bin/last"), bt):
                all_ok = False

    if all_ok:
        print("SELFTEST PASS")
    else:
        print("SELFTEST FAIL")
    return all_ok

# ---------------- main (self-test + plain.bin ratio) ----------------
def main():
    var ok = lz4_selftest()
    if not ok:
        return

    var data = read_all(String("debug/plain.bin"))
    var n = len(data)
    print("== plain.bin blocks ==")
    print("file_bytes", n)
    if n == 0:
        return
    var BS = 131072
    var tot_u = 0
    var tot_c = 0
    var bi = 0
    var off = 0
    var all_rt = True
    while off < n:
        var endp = off + BS
        if endp > n:
            endp = n
        var blk = List[UInt8]()
        for k in range(off, endp):
            blk.append(data[k])
        var comp = lz4_compress_best(blk)
        var dec = lz4_decode_ref(comp)
        if not _eq(blk, dec):
            all_rt = False
        var u = len(blk)
        var c = len(comp)
        tot_u += u
        tot_c += c
        var r = Float64(c) / Float64(u)
        print("blk", bi, "u", u, "c", c, "ratio", r)
        bi += 1
        off = endp
    var tr = Float64(tot_c) / Float64(tot_u)
    print("TOTAL", "u", tot_u, "c", tot_c, "ratio", tr)
    if all_rt:
        print("PLAIN ROUNDTRIP OK")
    else:
        print("PLAIN ROUNDTRIP FAIL")
