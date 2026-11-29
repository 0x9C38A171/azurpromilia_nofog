from std.ffi import external_call
from lz4hc_lib import lz4_compress_best
from std.sys import get_defined_int

# ============================================================
#  nofog.mojo  --  Azur Promilia (CN / com.manjuu.promilia)
#  version-independent "anti character-fog" UnityFS bundle patcher
#  Cross-compiled with Mojo -> aarch64 Android static ELF.
#  Main logic runs inside this binary.
# ============================================================

# ---------------- logging (fd 2, no Mojo print/runtime) ----------------
def log(s: String):
    var n: UInt64 = UInt64(s.byte_length())
    if n > 0:
        _ = external_call["write", Int64](Int32(2), s.unsafe_ptr(), n)
    var nl = String("\n")
    _ = external_call["write", Int64](Int32(2), nl.unsafe_ptr(), UInt64(1))

def int_to_str(v: Int) -> String:
    if v == 0:
        return String("0")
    var neg = v < 0
    var x = v if v >= 0 else -v
    var digits = List[UInt8]()
    while x > 0:
        digits.append(UInt8(48 + (x % 10)))
        x //= 10
    var out = List[UInt8]()
    if neg:
        out.append(UInt8(45))
    var k = len(digits) - 1
    while k >= 0:
        out.append(digits[k])
        k -= 1
    var sp = Span(unsafe_ptr=out.unsafe_ptr(), length=len(out))
    return String(unsafe_from_utf8=sp)

def log_kv(k: String, v: Int):
    log(k + String("=") + int_to_str(v))

def make_common_buf() -> List[UInt8]:
    # Unity common-string buffer (byte offsets; high-bit TypeTree string refs) [auto-gen]
    return hex_to_bytes(String("4141424200416e696d6174696f6e436c697000416e696d6174696f6e437572766500416e696d6174696f6e53746174650041727261790042617365004269744669656c640062697473657400626f6f6c006368617200436f6c6f725247424100436f6d706f6e656e74006461746100646571756500646f75626c650064796e616d69635f6172726179004661737450726f70657274794e616d6500666972737400666c6f617400466f6e740047616d654f626a6563740047656e65726963204d6f6e6f004772616469656e744e45570047554944004755495374796c6500696e74006c697374006c6f6e67206c6f6e67006d6170004d617472697834783466004d64466f7572004d6f6e6f4265686176696f7572004d6f6e6f536372697074006d5f4279746553697a65006d5f4375727665006d5f456469746f72436c6173734964656e746966696572006d5f456469746f7248696465466c616773006d5f456e61626c6564006d5f457874656e73696f6e507472006d5f47616d654f626a656374006d5f496e646578006d5f49734172726179006d5f4973537461746963006d5f4d657461466c6167006d5f4e616d65006d5f4f626a65637448696465466c616773006d5f507265666162496e7465726e616c006d5f507265666162506172656e744f626a656374006d5f536372697074006d5f537461746963456469746f72466c616773006d5f54797065006d5f56657273696f6e004f626a656374007061697200505074723c436f6d706f6e656e743e00505074723c47616d654f626a6563743e00505074723c4d6174657269616c3e00505074723c4d6f6e6f4265686176696f75723e00505074723c4d6f6e6f5363726970743e00505074723c4f626a6563743e00505074723c5072656661623e00505074723c5370726974653e00505074723c5465787441737365743e00505074723c546578747572653e00505074723c5465787475726532443e00505074723c5472616e73666f726d3e00507265666162005175617465726e696f6e660052656374660052656374496e7400526563744f6666736574007365636f6e64007365740073686f72740073697a650053496e7431360053496e7433320053496e7436340053496e743800737461746963766563746f7200737472696e670054657874417373657400546578744d657368005465787475726500546578747572653244005472616e73666f726d00547970656c657373446174610055496e7431360055496e7433320055496e7436340055496e743800756e7369676e656420696e7400756e7369676e6564206c6f6e67206c6f6e6700756e7369676e65642073686f727400766563746f7200566563746f72326600566563746f72336600566563746f723466006d5f536372697074696e67436c6173734964656e746966696572004772616469656e7400547970652a00696e74325f73746f7261676500696e74335f73746f7261676500426f756e6473496e74006d5f436f72726573706f6e64696e67536f757263654f626a656374006d5f507265666162496e7374616e6365006d5f50726566616241737365740046696c6553697a6500486173683132380052656e646572696e674c617965724d61736b0066697865645f617272617900456e746974794964004c6f616461626c654f626a6563744964004c6f616461626c655363656e6549640000000000000000000000000000"))

# ---------------- byte / endian helpers ----------------
def rd_u32be(b: List[UInt8], o: Int) -> UInt32:
    if o < 0 or o + 4 > len(b):
        return UInt32(0)
    return (UInt32(b[o]) << 24) | (UInt32(b[o+1]) << 16) | (UInt32(b[o+2]) << 8) | UInt32(b[o+3])

def rd_u32le(b: List[UInt8], o: Int) -> UInt32:
    if o < 0 or o + 4 > len(b):
        return UInt32(0)
    return UInt32(b[o]) | (UInt32(b[o+1]) << 8) | (UInt32(b[o+2]) << 16) | (UInt32(b[o+3]) << 24)

def rd_i32be(b: List[UInt8], o: Int) -> Int:
    var u = rd_u32be(b, o)
    if (u & UInt32(0x80000000)) != 0:
        return -Int(UInt32(0xFFFFFFFF) - u) - 1
    return Int(u)

def rd_u64be(b: List[UInt8], o: Int) -> UInt64:
    var hi = UInt64(rd_u32be(b, o))
    var lo = UInt64(rd_u32be(b, o + 4))
    return (hi << 32) | lo

def rd_i64be(b: List[UInt8], o: Int) -> Int:
    var u = rd_u64be(b, o)
    # interpret as signed
    if (u & UInt64(0x8000000000000000)) != 0:
        # two's complement negative
        return -Int((~u) + UInt64(1))
    return Int(u)

def rd_u64le(b: List[UInt8], o: Int) -> UInt64:
    var lo = UInt64(rd_u32le(b, o))
    var hi = UInt64(rd_u32le(b, o + 4))
    return (hi << 32) | lo

def wr_u32be(mut b: List[UInt8], o: Int, v: UInt32):
    b[o] = UInt8((v >> 24) & UInt32(0xFF))
    b[o+1] = UInt8((v >> 16) & UInt32(0xFF))
    b[o+2] = UInt8((v >> 8) & UInt32(0xFF))
    b[o+3] = UInt8(v & UInt32(0xFF))

def wr_u64be(mut b: List[UInt8], o: Int, v: UInt64):
    wr_u32be(b, o, UInt32((v >> 32) & UInt64(0xFFFFFFFF)))
    wr_u32be(b, o + 4, UInt32(v & UInt64(0xFFFFFFFF)))

def rd_cstr_at(b: List[UInt8], o: Int) -> String:
    var n = 0
    var i = o
    while i < len(b) and b[i] != 0:
        n += 1
        i += 1
    var tmp = List[UInt8]()
    for k in range(n):
        tmp.append(b[o + k])
    var sp = Span(unsafe_ptr=tmp.unsafe_ptr(), length=len(tmp))
    return String(unsafe_from_utf8=sp)

# ---------------- file IO ----------------
def read_all(path: String) -> List[UInt8]:
    var p = path
    var cpath = p.as_c_string_span()
    var fd = external_call["open", Int32](cpath, Int32(0), Int32(0))
    var out = List[UInt8]()
    if fd < 0:
        return out^
    var chunk = List[UInt8](length=262144, fill=0)
    while True:
        var n = external_call["read", Int64](fd, chunk.unsafe_ptr(), UInt64(262144))
        if n <= 0:
            break
        var nn = Int(n)
        for k in range(nn):
            out.append(chunk[k])
    _ = external_call["close", Int32](fd)
    return out^

def read_first(path: String, n: Int) -> List[UInt8]:
    var p = path
    var cpath = p.as_c_string_span()
    var out = List[UInt8]()
    var fd = external_call["open", Int32](cpath, Int32(0), Int32(0))
    if fd < 0:
        return out^
    var buf = List[UInt8](length=n, fill=0)
    var r = external_call["read", Int64](fd, buf.unsafe_ptr(), UInt64(n))
    _ = external_call["close", Int32](fd)
    var k = 0
    while k < Int(r) and k < n:
        out.append(buf[k])
        k += 1
    return out^

def write_all(path: String, b: List[UInt8]) -> Bool:
    var p = path
    var cpath = p.as_c_string_span()
    # O_WRONLY(1)|O_CREAT(64)|O_TRUNC(512) = 577 ; mode 0644 = 420
    var fd = external_call["open", Int32](cpath, Int32(577), Int32(420))
    if fd < 0:
        return False
    var total = len(b)
    var off = 0
    while off < total:
        var w = external_call["write", Int64](fd, b.unsafe_ptr().unsafe_offset(off), UInt64(total - off))
        if w <= 0:
            _ = external_call["close", Int32](fd)
            return False
        off += Int(w)
    _ = external_call["close", Int32](fd)
    return True

def file_exists(path: String) -> Bool:
    var p = path
    var cpath = p.as_c_string_span()
    var fd = external_call["open", Int32](cpath, Int32(0), Int32(0))
    if fd < 0:
        return False
    _ = external_call["close", Int32](fd)
    return True

def make_dirs(path: String):
    # mkdir -p style; ignore errors
    var p = path
    var cpath = p.as_c_string_span()
    _ = external_call["mkdir", Int32](cpath, Int32(493))  # 0755

# ---------------- CRC32 ----------------
def make_crc_table() -> List[UInt32]:
    var t = List[UInt32](length=256, fill=0)
    for i in range(256):
        var c: UInt32 = UInt32(i)
        for _ in range(8):
            if (c & UInt32(1)) != 0:
                c = (c >> 1) ^ UInt32(0xEDB88320)
            else:
                c = c >> 1
        t[i] = c
    return t^

def crc32_tab(b: List[UInt8], tab: List[UInt32]) -> UInt32:
    var c: UInt32 = 0xFFFFFFFF
    for i in range(len(b)):
        c = (c >> 8) ^ tab[Int((c ^ UInt32(b[i])) & UInt32(0xFF))]
    return c ^ 0xFFFFFFFF

# Solve M x = rhs over GF(2), 32 unknowns. rows: 33-bit (bit32 = rhs bit).
def gf2_solve(mut rows: List[UInt64]) -> Int:
    var where = List[Int](length=32, fill=-1)
    var row = 0
    for col in range(32):
        var bit: UInt64 = UInt64(1) << UInt64(col)
        var piv = -1
        for r in range(row, 32):
            if (rows[r] & bit) != 0:
                piv = r
                break
        if piv < 0:
            continue
        var tmp = rows[row]
        rows[row] = rows[piv]
        rows[piv] = tmp
        for r in range(32):
            if r != row and (rows[r] & bit) != 0:
                rows[r] = rows[r] ^ rows[row]
        where[col] = row
        row += 1
    var x: UInt32 = 0
    for col in range(32):
        var w = where[col]
        if w >= 0 and ((rows[w] >> 32) & UInt64(1)) != 0:
            x = x | (UInt32(1) << UInt32(col))
    return Int(x)

# Set 4 bytes at pos so that crc32(b) == target. Returns True on success.
def patch_crc(mut b: List[UInt8], target: UInt32, pos: Int, tab: List[UInt32]) -> Bool:
    for k in range(4):
        b[pos + k] = 0
    var base = crc32_tab(b, tab)
    var cols = List[UInt32](length=32, fill=0)
    for j in range(32):
        var byte_i = pos + (j // 8)
        var bitn = UInt32(1) << UInt32(j % 8)
        var saved = b[byte_i]
        b[byte_i] = saved | UInt8(bitn)
        var cc = crc32_tab(b, tab)
        b[byte_i] = saved
        cols[j] = cc ^ base
    var rhs = target ^ base
    var rows = List[UInt64](length=32, fill=0)
    for r in range(32):
        var m: UInt64 = 0
        for j in range(32):
            if ((cols[j] >> UInt32(r)) & UInt32(1)) != 0:
                m = m | (UInt64(1) << UInt64(j))
        if ((rhs >> UInt32(r)) & UInt32(1)) != 0:
            m = m | (UInt64(1) << UInt64(32))
        rows[r] = m
    var x = UInt32(gf2_solve(rows))
    var chk: UInt32 = 0
    for j in range(32):
        if ((x >> UInt32(j)) & UInt32(1)) != 0:
            chk = chk ^ cols[j]
    if chk != rhs:
        return False
    for k in range(4):
        b[pos + k] = UInt8((x >> UInt32(8 * k)) & UInt32(0xFF))
    return crc32_tab(b, tab) == target

# ---------------- LZ4 block ----------------
def lz4_decompress(src: List[UInt8], so: Int, slen: Int, dlen: Int) -> List[UInt8]:
    var dst = List[UInt8](length=dlen, fill=0)
    var ip = so
    var iend = so + slen
    var op = 0
    while ip < iend:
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
            if op < dlen:
                dst[op] = src[ip]
            op += 1
            ip += 1
        if ip >= iend:
            break
        var off = Int(src[ip]) | (Int(src[ip+1]) << 8)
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
        var mpos = op - off
        for _k in range(mlen):
            if op < dlen:
                dst[op] = dst[mpos]
            op += 1
            mpos += 1
    return dst^

def lz4_compress(b: List[UInt8]) -> List[UInt8]:
    var out = List[UInt8]()
    var n = len(b)
    if n == 0:
        return out^
    var ht = List[Int](length=4096, fill=-1)
    var anchor = 0
    var ip = 0
    var limit = n - 12
    while ip < limit:
        var v = UInt32(b[ip]) | (UInt32(b[ip+1]) << 8) | (UInt32(b[ip+2]) << 16) | (UInt32(b[ip+3]) << 24)
        var h = Int(((v * UInt32(2654435761)) >> 20) & UInt32(4095))
        var rpos = ht[h]
        ht[h] = ip
        var matched = False
        if rpos >= 0 and (ip - rpos) < 65535:
            if b[rpos] == b[ip] and b[rpos+1] == b[ip+1] and b[rpos+2] == b[ip+2] and b[rpos+3] == b[ip+3]:
                matched = True
        if not matched:
            ip += 1
            continue
        var mlen = 4
        while (ip + mlen) < (n - 5) and b[rpos + mlen] == b[ip + mlen]:
            mlen += 1
        var litlen = ip - anchor
        var tok_hi = litlen if litlen < 15 else 15
        var mcode = mlen - 4
        var tok_lo = mcode if mcode < 15 else 15
        out.append(UInt8((tok_hi << 4) | tok_lo))
        if litlen >= 15:
            var rem = litlen - 15
            while rem >= 255:
                out.append(UInt8(255))
                rem -= 255
            out.append(UInt8(rem))
        for k in range(litlen):
            out.append(b[anchor + k])
        var off = ip - rpos
        out.append(UInt8(off & 0xFF))
        out.append(UInt8((off >> 8) & 0xFF))
        if mcode >= 15:
            var rem2 = mcode - 15
            while rem2 >= 255:
                out.append(UInt8(255))
                rem2 -= 255
            out.append(UInt8(rem2))
        ip += mlen
        anchor = ip
    var litlen2 = n - anchor
    var th = litlen2 if litlen2 < 15 else 15
    out.append(UInt8(th << 4))
    if litlen2 >= 15:
        var rem3 = litlen2 - 15
        while rem3 >= 255:
            out.append(UInt8(255))
            rem3 -= 255
        out.append(UInt8(rem3))
    for k in range(litlen2):
        out.append(b[anchor + k])
    return out^

def lz4_compress_hc(b: List[UInt8]) -> List[UInt8]:
    # 哈希链 + 懒惰匹配的 LZ4HC 级压缩（用于等长重压，追求 <= 原 LZ4HC 尺寸）
    var out = List[UInt8]()
    var n = len(b)
    if n == 0:
        return out^
    var HSIZE = 65536
    var HMASK = 65535
    var head = List[Int](length=HSIZE, fill=-1)
    var prev = List[Int](length=n, fill=-1)
    var anchor = 0
    var ip = 0
    var mflimit = n - 12
    if mflimit < 0:
        mflimit = 0
    while ip < mflimit:
        var v = Int(b[ip]) | (Int(b[ip+1]) << 8) | (Int(b[ip+2]) << 16) | (Int(b[ip+3]) << 24)
        var h = ((v * 2654435761) >> 16) & HMASK
        var cand = head[h]
        prev[ip] = cand
        head[h] = ip
        var best = 0
        var bestoff = 0
        var tries = 0
        var c = cand
        while c >= 0 and tries < 64 and (ip - c) <= 65535:
            if b[c] == b[ip] and (best == 0 or (c + best < n and b[c + best] == b[ip + best])):
                var l = 0
                while (ip + l) < (n - 5) and b[c + l] == b[ip + l]:
                    l += 1
                if l > best:
                    best = l
                    bestoff = ip - c
                    if l >= 160:
                        break
            c = prev[c]
            tries += 1
        if best >= 4:
            var nextbest = 0
            if ip + 1 < mflimit:
                var v2 = Int(b[ip+1]) | (Int(b[ip+2]) << 8) | (Int(b[ip+3]) << 16) | (Int(b[ip+4]) << 24)
                var h2 = ((v2 * 2654435761) >> 14) & HMASK
                var c2 = head[h2]
                var t2 = 0
                while c2 >= 0 and t2 < 32 and (ip + 1 - c2) <= 65535:
                    if b[c2] == b[ip+1] and (nextbest == 0 or (c2 + nextbest < n and b[c2 + nextbest] == b[ip + 1 + nextbest])):
                        var l2 = 0
                        while (ip + 1 + l2) < (n - 5) and b[c2 + l2] == b[ip + 1 + l2]:
                            l2 += 1
                        if l2 > nextbest:
                            nextbest = l2
                    c2 = prev[c2]
                    t2 += 1
            if nextbest > best:
                ip += 1
                continue
            var litlen = ip - anchor
            var mlen = best
            var tok_hi = litlen if litlen < 15 else 15
            var mcode = mlen - 4
            var tok_lo = mcode if mcode < 15 else 15
            out.append(UInt8((tok_hi << 4) | tok_lo))
            if litlen >= 15:
                var rem = litlen - 15
                while rem >= 255:
                    out.append(UInt8(255))
                    rem -= 255
                out.append(UInt8(rem))
            for k in range(litlen):
                out.append(b[anchor + k])
            out.append(UInt8(bestoff & 0xFF))
            out.append(UInt8((bestoff >> 8) & 0xFF))
            if mcode >= 15:
                var rem2 = mcode - 15
                while rem2 >= 255:
                    out.append(UInt8(255))
                    rem2 -= 255
                out.append(UInt8(rem2))
            var k2 = ip + 1
            var endm = ip + best
            while k2 < endm:
                if k2 < mflimit:
                    var vv = Int(b[k2]) | (Int(b[k2+1]) << 8) | (Int(b[k2+2]) << 16) | (Int(b[k2+3]) << 24)
                    var hh = ((vv * 2654435761) >> 16) & HMASK
                    prev[k2] = head[hh]
                    head[hh] = k2
                k2 += 1
            ip += best
            anchor = ip
        else:
            ip += 1
    var litlen2 = n - anchor
    var th = litlen2 if litlen2 < 15 else 15
    out.append(UInt8(th << 4))
    if litlen2 >= 15:
        var rem3 = litlen2 - 15
        while rem3 >= 255:
            out.append(UInt8(255))
            rem3 -= 255
        out.append(UInt8(rem3))
    for k in range(litlen2):
        out.append(b[anchor + k])
    return out^

# ---------------- AES-128 (encrypt only) ----------------
def gf_mul(a: Int, b: Int) -> Int:
    var x = a & 0xFF
    var y = b & 0xFF
    var r = 0
    while y > 0:
        if (y & 1) != 0:
            r = r ^ x
        var hi = x & 0x80
        x = (x << 1) & 0xFF
        if hi != 0:
            x = x ^ 0x1B
        y >>= 1
    return r & 0xFF

def rotl8(v: Int, n: Int) -> Int:
    var x = v & 0xFF
    return ((x << n) | (x >> (8 - n))) & 0xFF

def aes_make_sbox() -> List[UInt8]:
    var sb = List[UInt8](length=256, fill=0)
    sb[0] = UInt8(0x63)
    for x in range(1, 256):
        var inv = 0
        for y in range(1, 256):
            if gf_mul(x, y) == 1:
                inv = y
                break
        var s = inv ^ rotl8(inv, 1) ^ rotl8(inv, 2) ^ rotl8(inv, 3) ^ rotl8(inv, 4) ^ 0x63
        sb[x] = UInt8(s & 0xFF)
    return sb^

def aes_expand(key: List[UInt8], sb: List[UInt8]) -> List[UInt8]:
    var w = List[UInt8](length=176, fill=0)
    for i in range(16):
        w[i] = key[i]
    var rcon = 1
    var i = 16
    while i < 176:
        var t0 = Int(w[i-4])
        var t1 = Int(w[i-3])
        var t2 = Int(w[i-2])
        var t3 = Int(w[i-1])
        if (i % 16) == 0:
            var tmp = t0
            t0 = t1
            t1 = t2
            t2 = t3
            t3 = tmp
            t0 = Int(sb[t0])
            t1 = Int(sb[t1])
            t2 = Int(sb[t2])
            t3 = Int(sb[t3])
            t0 = t0 ^ rcon
            rcon = gf_mul(rcon, 2)
        w[i] = UInt8((Int(w[i-16]) ^ t0) & 0xFF)
        w[i+1] = UInt8((Int(w[i-15]) ^ t1) & 0xFF)
        w[i+2] = UInt8((Int(w[i-14]) ^ t2) & 0xFF)
        w[i+3] = UInt8((Int(w[i-13]) ^ t3) & 0xFF)
        i += 4
    return w^

def aes_encrypt(rk: List[UInt8], inp: List[UInt8], sb: List[UInt8]) -> List[UInt8]:
    var s = List[UInt8](length=16, fill=0)
    for i in range(16):
        s[i] = UInt8(Int(inp[i]) ^ Int(rk[i]))
    for rnd in range(1, 11):
        for i in range(16):
            s[i] = sb[Int(s[i])]
        var t = List[UInt8](length=16, fill=0)
        for r in range(4):
            for c in range(4):
                t[r + 4*c] = s[r + 4*((c + r) % 4)]
        for i in range(16):
            s[i] = t[i]
        if rnd != 10:
            for c in range(4):
                var a0 = Int(s[4*c])
                var a1 = Int(s[4*c+1])
                var a2 = Int(s[4*c+2])
                var a3 = Int(s[4*c+3])
                s[4*c] = UInt8((gf_mul(a0,2) ^ gf_mul(a1,3) ^ a2 ^ a3) & 0xFF)
                s[4*c+1] = UInt8((a0 ^ gf_mul(a1,2) ^ gf_mul(a2,3) ^ a3) & 0xFF)
                s[4*c+2] = UInt8((a0 ^ a1 ^ gf_mul(a2,2) ^ gf_mul(a3,3)) & 0xFF)
                s[4*c+3] = UInt8((gf_mul(a0,3) ^ a1 ^ a2 ^ gf_mul(a3,2)) & 0xFF)
        for i in range(16):
            s[i] = UInt8(Int(s[i]) ^ Int(rk[rnd*16 + i]))
    return s^

struct DB3:
    var v: Int
    var o: Int
    var i: Int
    def __init__(out self, v: Int, o: Int, i: Int):
        self.v = v
        self.o = o
        self.i = i

# ---------------- UnityCN (Manjuu variant) ----------------
struct UnityCN:
    var index: List[UInt8]
    var sub: List[UInt8]
    def __init__(out self, index: List[UInt8], sub: List[UInt8]):
        self.index = index.copy()
        self.sub = sub.copy()

def unitycn_from_vectors(key: List[UInt8], vdata: List[UInt8], vkey: List[UInt8], sb: List[UInt8]) -> UnityCN:
    var rk = aes_expand(key, sb)
    var enc = aes_encrypt(rk, vkey, sb)
    var res = List[UInt8](length=16, fill=0)
    for i in range(16):
        res[i] = UInt8(Int(enc[i]) ^ Int(vdata[i]))
    var nib = List[UInt8]()
    for i in range(16):
        nib.append(UInt8(Int(res[i]) >> 4))
        nib.append(UInt8(Int(res[i]) & 0xF))
    var idx_table = List[UInt8](length=16, fill=0)
    for i in range(16):
        idx_table[i] = nib[i]
    var raw = List[UInt8](length=16, fill=0)
    for i in range(16):
        raw[i] = nib[16 + i]
    var sub = List[UInt8](length=16, fill=0)
    for i in range(16):
        var k = (i % 4) * 4 + (i // 4)
        sub[k] = raw[i]
    return UnityCN(idx_table, sub)

def unitycn_tables(mut idx_out: List[UInt8], mut sub_out: List[UInt8], key: List[UInt8], vdata: List[UInt8], vkey: List[UInt8], sb: List[UInt8]):
    var rk = aes_expand(key, sb)
    var enc = aes_encrypt(rk, vkey, sb)
    var nib = List[UInt8]()
    for i in range(16):
        var r = UInt8(Int(enc[i]) ^ Int(vdata[i]))
        nib.append(UInt8(Int(r) >> 4))
        nib.append(UInt8(Int(r) & 0xF))
    for i in range(16):
        idx_out.append(nib[i])
    var raw = List[UInt8](length=16, fill=0)
    for i in range(16):
        raw[i] = nib[16 + i]
    for i in range(16):
        sub_out.append(UInt8(0))
    for i in range(16):
        var k = (i % 4) * 4 + (i // 4)
        sub_out[k] = raw[i]

def ucn_db(mut buf: List[UInt8], abs: Int, so: Int, sidx: Int, indexT: List[UInt8], subT: List[UInt8]) -> DB3:
    var b = Int(subT[((sidx >> 2) & 3) + 4]) + Int(subT[sidx & 3]) + Int(subT[((sidx >> 4) & 3) + 8]) + Int(subT[(((sidx % 256) >> 6)) + 12])
    var curval = Int(buf[abs + so])
    var newval = (((Int(indexT[curval & 0xF]) - b) & 0xF) | (0x10 * (Int(indexT[curval >> 4]) - b))) & 0xFF
    buf[abs + so] = UInt8(newval & 0xFF)
    return DB3(newval, so + 1, sidx + 1)

def ucn_decrypt(mut buf: List[UInt8], base: Int, size: Int, start_blk: Int, indexT: List[UInt8], subT: List[UInt8]):
    var offset = 0
    var blk = start_blk
    while offset < size:
        var remaining = size - offset
        var so = 0
        var sidx = blk
        var r = ucn_db(buf, base + offset, so, sidx, indexT, subT)
        so = r.o
        sidx = r.i
        var cur = r.v
        var byteHigh = cur >> 4
        var byteLow = cur & 0xF
        if byteHigh == 0xF:
            var bb = 0xFF
            while bb == 0xFF:
                r = ucn_db(buf, base + offset, so, sidx, indexT, subT)
                so = r.o
                sidx = r.i
                bb = r.v
                byteHigh += bb
        so += byteHigh
        if so < remaining:
            r = ucn_db(buf, base + offset, so, sidx, indexT, subT)
            so = r.o
            sidx = r.i
            r = ucn_db(buf, base + offset, so, sidx, indexT, subT)
            so = r.o
            sidx = r.i
            if byteLow == 0xF:
                var bb2 = 0xFF
                while bb2 == 0xFF:
                    r = ucn_db(buf, base + offset, so, sidx, indexT, subT)
                    so = r.o
                    sidx = r.i
                    bb2 = r.v
        offset += so
        blk += 1

def ucn_db_enc(mut buf: List[UInt8], abs: Int, so: Int, sidx: Int, indexT: List[UInt8], subT: List[UInt8], inv: List[UInt8]) -> DB3:
    var b = Int(subT[((sidx >> 2) & 3) + 4]) + Int(subT[sidx & 3]) + Int(subT[((sidx >> 4) & 3) + 8]) + Int(subT[(((sidx % 256) >> 6)) + 12])
    var v = Int(buf[abs + so])
    var out = (Int(inv[((v >> 4) + b) & 15]) * 16) + Int(inv[((v & 15) + b) & 15])
    buf[abs + so] = UInt8(out & 0xFF)
    return DB3(v, so + 1, sidx + 1)

def ucn_encrypt(mut buf: List[UInt8], base: Int, size: Int, start_blk: Int, indexT: List[UInt8], subT: List[UInt8]):
    var inv = List[UInt8](length=16, fill=0)
    for i in range(16):
        inv[Int(indexT[i]) & 0xF] = UInt8(i)
    var offset = 0
    var blk = start_blk
    while offset < size:
        var remaining = size - offset
        var so = 0
        var sidx = blk
        var r = ucn_db_enc(buf, base + offset, so, sidx, indexT, subT, inv)
        so = r.o
        sidx = r.i
        var cur = r.v
        var byteHigh = cur >> 4
        var byteLow = cur & 0xF
        if byteHigh == 0xF:
            var bb = 0xFF
            while bb == 0xFF:
                r = ucn_db_enc(buf, base + offset, so, sidx, indexT, subT, inv)
                so = r.o
                sidx = r.i
                bb = r.v
                byteHigh += bb
        so += byteHigh
        if so < remaining:
            r = ucn_db_enc(buf, base + offset, so, sidx, indexT, subT, inv)
            so = r.o
            sidx = r.i
            r = ucn_db_enc(buf, base + offset, so, sidx, indexT, subT, inv)
            so = r.o
            sidx = r.i
            if byteLow == 0xF:
                var bb2 = 0xFF
                while bb2 == 0xFF:
                    r = ucn_db_enc(buf, base + offset, so, sidx, indexT, subT, inv)
                    so = r.o
                    sidx = r.i
                    bb2 = r.v
        offset += so
        blk += 1

# ============================================================
#  UnityFS container  +  SerializedFile / TypeTree patcher
# ============================================================

def g_u32(b: List[UInt8], o: Int, be: Bool) -> UInt32:
    return rd_u32be(b, o) if be else rd_u32le(b, o)

def g_u16(b: List[UInt8], o: Int, be: Bool) -> Int:
    if be:
        return (Int(b[o]) << 8) | Int(b[o+1])
    return Int(b[o]) | (Int(b[o+1]) << 8)

def g_i32(b: List[UInt8], o: Int, be: Bool) -> Int:
    var u = g_u32(b, o, be)
    if (u & UInt32(0x80000000)) != 0:
        return -Int(UInt32(0xFFFFFFFF) - u) - 1
    return Int(u)

def g_i64(b: List[UInt8], o: Int, be: Bool) -> Int:
    var hi: UInt32 = 0
    var lo: UInt32 = 0
    if be:
        hi = rd_u32be(b, o)
        lo = rd_u32be(b, o + 4)
    else:
        lo = rd_u32le(b, o)
        hi = rd_u32le(b, o + 4)
    var u = (UInt64(hi) << 32) | UInt64(lo)
    if (u & UInt64(0x8000000000000000)) != 0:
        return -Int((~u) + UInt64(1))
    return Int(u)

def cstr_len(b: List[UInt8], o: Int) -> Int:
    var i = o
    while i < len(b) and b[i] != 0:
        i += 1
    return i - o

def align_up(p: Int, a: Int) -> Int:
    return (p + a - 1) // a * a

# ---- target field classification (from reference nofog.py) ----
def target_kind(name: String) -> Int:
    # 1=float->0.0 ; 2=float->-360 ; 3=float->-361 ; 4=int->0 ; 0=none
    if name == "void_distance" or name == "hide_distance" or name == "void_npc_distance" or name == "void_npc_radius" or name == "voidNpcRadius":
        return 1
    if name == "void_start_angle" or name == "void_npc_angle" or name == "void_start_angle_mount":
        return 2
    if name == "void_max_angle" or name == "void_max_angle_mount":
        return 3
    if name == "void_coefficient":
        return 4
    return 0

def write_target(mut plain: List[UInt8], off: Int, kind: Int, be: Bool):
    # little-endian float bits: 0.0=00000000, -360=0000B4C3, -361=0080B4C3
    var b0: UInt8 = 0
    var b1: UInt8 = 0
    var b2: UInt8 = 0
    var b3: UInt8 = 0
    if kind == 2:
        b2 = UInt8(0xB4)
        b3 = UInt8(0xC3)
    elif kind == 3:
        b1 = UInt8(0x80)
        b2 = UInt8(0xB4)
        b3 = UInt8(0xC3)
    if be:
        plain[off] = b3
        plain[off+1] = b2
        plain[off+2] = b1
        plain[off+3] = b0
    else:
        plain[off] = b0
        plain[off+1] = b1
        plain[off+2] = b2
        plain[off+3] = b3

def prim_size(t: String) -> Int:
    if t == "SInt8" or t == "UInt8" or t == "char" or t == "bool":
        return 1
    if t == "short" or t == "SInt16" or t == "unsigned short" or t == "UInt16":
        return 2
    if t == "int" or t == "SInt32" or t == "unsigned int" or t == "UInt32" or t == "Type*" or t == "float":
        return 4
    if t == "long long" or t == "SInt64" or t == "unsigned long long" or t == "UInt64" or t == "FileSize" or t == "double":
        return 8
    return -1

struct TTree:
    var lvl: List[Int]
    var bsz: List[Int]
    var mfl: List[Int]
    var tfl: List[Int]
    var typ: List[String]
    var nam: List[String]
    var n: Int
    def __init__(out self):
        self.lvl = List[Int]()
        self.bsz = List[Int]()
        self.mfl = List[Int]()
        self.tfl = List[Int]()
        self.typ = List[String]()
        self.nam = List[String]()
        self.n = 0

def child_after(tt: TTree, i: Int) -> Int:
    var j = i + 1
    while j < tt.n and tt.lvl[j] > tt.lvl[i]:
        j += 1
    return j

def slice_copy(b: List[UInt8], o: Int, n: Int) -> List[UInt8]:
    var r = List[UInt8]()
    for k in range(n):
        r.append(b[o + k])
    return r^

def read_blob_string(b: List[UInt8], value: UInt32, sbbase: Int, comm: List[UInt8]) -> String:
    if (value & UInt32(0x80000000)) == 0:
        return rd_cstr_at(b, sbbase + Int(value))
    var id = Int(value & UInt32(0x7FFFFFFF))
    if id >= 0 and id < len(comm):
        return rd_cstr_at(comm, id)
    return int_to_str(id)

def skip_tt(tt: TTree, b: List[UInt8], i: Int, pos_in: Int, be: Bool) -> Int:
    var pos = pos_in
    var lv = tt.lvl[i]
    var mf = tt.mfl[i]
    var al = (mf & 0x4000) != 0
    var t = tt.typ[i]
    var ps = prim_size(t)
    if ps >= 0:
        pos += ps
    elif t == "string":
        var ln = g_i32(b, pos, be)
        pos += 4
        if ln > 0:
            pos += ln
        pos = align_up(pos, 4)
    elif t == "TypelessData":
        var ln2 = g_i32(b, pos, be)
        pos += 4
        if ln2 > 0:
            pos += ln2
    elif t == "pair":
        var c0 = i + 1
        pos = skip_tt(tt, b, c0, pos, be)
        var c1 = child_after(tt, c0)
        pos = skip_tt(tt, b, c1, pos, be)
    elif (i + 1) < tt.n and tt.lvl[i+1] == (lv + 1) and tt.typ[i+1] == "Array":
        if (tt.mfl[i+1] & 0x4000) != 0:
            al = True
        var cnt = g_i32(b, pos, be)
        pos += 4
        var arrnode = i + 1
        var c_first = arrnode + 1
        var subtype = child_after(tt, c_first)
        for _e in range(cnt):
            pos = skip_tt(tt, b, subtype, pos, be)
    else:
        var j = i + 1
        while j < tt.n and tt.lvl[j] == (lv + 1):
            pos = skip_tt(tt, b, j, pos, be)
            j = child_after(tt, j)
    if al:
        pos = align_up(pos, 4)
    return pos

def tt_has_target(tt: TTree) -> Bool:
    if tt.n < 2:
        return False
    var j = 1
    while j < tt.n and tt.lvl[j] == 1:
        if target_kind(tt.nam[j]) > 0:
            return True
        j = child_after(tt, j)
    return False

def patch_sf(mut plain: List[UInt8], base: Int, size: Int, sb: List[UInt8], comm: List[UInt8]) -> Int:
    var total = 0
    var msize = g_u32(plain, base, True)
    var fsize = g_u32(plain, base + 4, True)
    var version = Int(g_u32(plain, base + 8, True))
    var doff = Int(g_u32(plain, base + 12, True))
    var be = True
    var meta_start = 0
    if version >= 22:
        be = plain[base + 16] != 0
        doff = Int(g_i64(plain, base + 32, True))   # v22: data_offset 是 i64(8)
        meta_start = base + 48
    elif version >= 9:
        var fsz = Int(fsize)
        var msz = Int(msize)
        be = plain[base + fsz - msz] != 0
        meta_start = base + fsz - msz + 4
    else:
        return 0
    var q = meta_start
    var ul = cstr_len(plain, q)
    q += ul + 1
    q += 4  # target platform
    var ett = plain[q] != 0
    q += 1
    var tcount = g_i32(plain, q, be)
    q += 4
    var trees = List[TTree]()
    for _ti in range(tcount):
        var class_id = g_i32(plain, q, be)
        q += 4
        q += 1  # is_stripped
        q += 2  # script_type_index
        var need_script = (class_id == 114) or (version < 16 and class_id < 0)
        if version >= 13:
            if need_script:
                q += 16  # script_id (Hash128)
            q += 16      # old_type_hash (Hash128)  <-- 每个 type 都有
        var tt = TTree()
        if ett:
            var node_size = 32 if version >= 19 else 24
            var p2 = q
            var node_count = g_i32(plain, p2, be)
            p2 += 4
            var sbsz = g_i32(plain, p2, be)
            p2 += 4
            var nodes_start = p2
            var sbbase = p2 + node_count * node_size
            for k in range(node_count):
                var no = nodes_start + k * node_size
                var lv = Int(plain[no + 2])
                var ts_off = g_u32(plain, no + 4, be)
                var nm_off = g_u32(plain, no + 8, be)
                var bsz_ = g_i32(plain, no + 12, be)
                var mf_ = g_i32(plain, no + 20, be)
                tt.lvl.append(lv)
                tt.bsz.append(bsz_)
                tt.mfl.append(mf_)
                tt.tfl.append(0)
                tt.typ.append(read_blob_string(plain, ts_off, sbbase, comm))
                tt.nam.append(read_blob_string(plain, nm_off, sbbase, comm))
            tt.n = node_count
            q = sbbase + sbsz
        if version >= 21:
            var depc = g_i32(plain, q, be)
            q += 4
            q += depc * 4
        trees.append(tt^)
    var ocount = g_i32(plain, q, be)
    q += 4
    var op = q
    for _oi in range(ocount):
        op = align_up(op, 4)
        var pid = g_i64(plain, op, be)
        var bs: Int
        var bsz: Int
        var tid: Int
        if version >= 22:
            bs = Int(g_i64(plain, op + 8, be))   # byte_start i64
            bsz = Int(g_u32(plain, op + 16, be))
            tid = g_i32(plain, op + 20, be)
            op += 24
        else:
            bs = Int(g_u32(plain, op + 8, be))
            bsz = Int(g_u32(plain, op + 12, be))
            tid = g_i32(plain, op + 16, be)
            op += 20
        if tid >= 0 and tid < len(trees):
            ref tt = trees[tid]
            if tt_has_target(tt):
                var pos = base + doff + bs
                var j = 1
                while j < tt.n and tt.lvl[j] == 1:
                    var k = target_kind(tt.nam[j])
                    var ty = tt.typ[j]
                    if k > 0 and (ty == "float" or ty == "int" or ty == "SInt32" or ty == "UInt32" or ty == "unsigned int"):
                        write_target(plain, pos, k, be)
                        total += 1
                    pos = skip_tt(tt, plain, j, pos, be)
                    j = child_after(tt, j)
    return total

# ---------------- UnityFS container ----------------
@fieldwise_init
struct UFS:
    var ok: Bool
    var version: Int
    var size: Int
    var cs: Int
    var us: Int
    var flags: Int
    var hp: Int
    var he: Int
    var ep: Int
    var encrypted: Bool
    var comp: Int
    var start: Int

def parse_ufs(b: List[UInt8]) -> UFS:
    var r = UFS(False, 0, 0, 0, 0, 0, 0, 0, 0, False, 0, 0)
    if len(b) < 32:
        return r^
    var sl = cstr_len(b, 0)
    var sig = rd_cstr_at(b, 0)
    if sig != String("UnityFS"):
        return r^
    var p = sl + 1
    var version = Int(rd_u32be(b, p))
    p += 4
    var pl = cstr_len(b, p)
    p += pl + 1
    var el = cstr_len(b, p)
    p += el + 1
    var hp = p
    var size = rd_i64be(b, p)
    p += 8
    var cs = Int(rd_u32be(b, p))
    p += 4
    var us = Int(rd_u32be(b, p))
    p += 4
    var flags = Int(rd_u32be(b, p))
    p += 4
    var he = p
    var encrypted = (flags & 0x400) != 0
    if encrypted:
        p += 70
    var ep = p
    if version >= 7:
        p = align_up(p, 16)
    var start = p
    return UFS(True, version, size, cs, us, flags, hp, he, ep, encrypted, flags & 0x3F, start)

struct UFSMeta:
    var ok: Bool
    var blk_usize: List[Int]
    var blk_csize: List[Int]
    var blk_flags: List[Int]
    var blk_off: List[Int]
    var dir_off: List[Int]
    var dir_size: List[Int]
    var dir_flags: List[Int]
    var dir_path: List[String]
    var bi_hash: List[UInt8]
    def __init__(out self):
        self.ok = False
        self.blk_usize = List[Int]()
        self.blk_csize = List[Int]()
        self.blk_flags = List[Int]()
        self.blk_off = List[Int]()
        self.dir_off = List[Int]()
        self.dir_size = List[Int]()
        self.dir_flags = List[Int]()
        self.dir_path = List[String]()
        self.bi_hash = List[UInt8]()

def ufs_extract(mut meta: UFSMeta, h: UFS, b: List[UInt8], key: List[UInt8], sb: List[UInt8], cap: Int) -> List[UInt8]:
    var plain = List[UInt8]()
    var ucn_index = List[UInt8]()
    var ucn_sub = List[UInt8]()
    if h.encrypted:
        if len(key) != 16:
            meta.ok = False
            return plain^
        var vdata = slice_copy(b, h.he + 4, 16)
        var vkey = slice_copy(b, h.he + 20, 16)
        unitycn_tables(ucn_index, ucn_sub, key, vdata, vkey, sb)
    var bi_off = 0
    if (h.flags & 0x80) != 0:
        bi_off = h.size - h.cs
    else:
        bi_off = h.start
    var cbi = slice_copy(b, bi_off, h.cs)
    if h.encrypted and (h.flags & 0x100) != 0 and h.comp != 0:
        ucn_decrypt(cbi, 0, h.cs, 0, ucn_index, ucn_sub)
    var info = List[UInt8]()
    if h.comp == 0:
        info = cbi^
    elif h.comp == 2 or h.comp == 3:
        info = lz4_decompress(cbi, 0, h.cs, h.us)
    else:
        meta.ok = False
        return plain^
    var p = 0
    meta.bi_hash = slice_copy(info, 0, 16)
    p = 16
    var cnt = g_i32(info, p, True)
    p += 4
    for _i in range(cnt):
        var usz = Int(g_u32(info, p, True))
        var csz = Int(g_u32(info, p + 4, True))
        var bfl = g_u16(info, p + 8, True)
        p += 10
        var offv = -1
        if h.version >= 9:
            offv = Int(rd_u64be(info, p))
            p += 8
        meta.blk_usize.append(usz)
        meta.blk_csize.append(csz)
        meta.blk_flags.append(bfl)
        meta.blk_off.append(offv)
    var nd = g_i32(info, p, True)
    p += 4
    for _n in range(nd):
        var do = g_i64(info, p, True)
        p += 8
        var ds = g_i64(info, p, True)
        p += 8
        var df = Int(g_u32(info, p, True))
        p += 4
        var pl2 = cstr_len(info, p)
        var path = rd_cstr_at(info, p)
        p += pl2 + 1
        meta.dir_off.append(do)
        meta.dir_size.append(ds)
        meta.dir_flags.append(df)
        meta.dir_path.append(path)
    var data_begin = 0
    if (h.flags & 0x80) != 0:
        data_begin = h.start
    else:
        data_begin = h.start + h.cs
    if (h.flags & 0x200) != 0:
        data_begin = align_up(data_begin, 16)
    var cursor = data_begin
    for i in range(len(meta.blk_csize)):
        var csz = meta.blk_csize[i]
        var boff = cursor
        if meta.blk_off[i] >= 0:
            boff = data_begin + meta.blk_off[i]
        var blk = slice_copy(b, boff, csz)
        var bfl = meta.blk_flags[i]
        var ci = bfl & 0x3F
        if h.encrypted and (bfl & 0x100) != 0 and ci != 0:
            ucn_decrypt(blk, 0, csz, i, ucn_index, ucn_sub)
        var dec = List[UInt8]()
        if ci == 0:
            dec = blk^
        elif ci == 2 or ci == 3:
            dec = lz4_decompress(blk, 0, csz, meta.blk_usize[i])
        for k in range(len(dec)):
            plain.append(dec[k])
        cursor += csz
        if cap > 0 and len(plain) >= cap:
            break
    meta.ok = True
    return plain^

def _eqb(a: List[UInt8], b: List[UInt8]) -> Bool:
    if len(a) != len(b):
        return False
    for i in range(len(a)):
        if a[i] != b[i]:
            return False
    return True

def try_literal_patch(comp: List[UInt8], new_pt: List[UInt8]) -> List[UInt8]:
    # Rewrite only the literal bytes of an (already decrypted) LZ4 block so it
    # decodes to new_pt, WITHOUT changing the compressed size. Empty if impossible.
    var empty = List[UInt8]()
    var out = comp.copy()
    var n = len(out)
    var np = len(new_pt)
    var ip = 0
    var op = 0
    while ip < n:
        var token = Int(out[ip])
        ip += 1
        var lit = token >> 4
        if lit == 15:
            while ip < n and out[ip] == UInt8(255):
                lit += 255
                ip += 1
            if ip >= n:
                return empty^
            lit += Int(out[ip])
            ip += 1
        if ip + lit > n or op + lit > np:
            return empty^
        for k in range(lit):
            out[ip + k] = new_pt[op + k]
        ip += lit
        op += lit
        if ip >= n:
            break
        if ip + 2 > n:
            return empty^
        ip += 2  # offset (unused for literal patching)
        var mlen = token & 0xF
        if mlen == 15:
            while ip < n and out[ip] == UInt8(255):
                mlen += 255
                ip += 1
            if ip >= n:
                return empty^
            mlen += Int(out[ip])
            ip += 1
        mlen += 4
        op += mlen
    if op != np:
        return empty^
    var dec = lz4_decompress(out, 0, len(out), np)
    if len(dec) != np:
        return empty^
    for i in range(np):
        if dec[i] != new_pt[i]:
            return empty^
    return out^

# 等长原位重编码：只重压“被改”block，零填充回原 csize，blocksInfo/总大小不变，最后 CRC 配平
def ufs_repack_inplace(h: UFS, b: List[UInt8], meta: UFSMeta, plain: List[UInt8], key: List[UInt8], sb: List[UInt8], tab: List[UInt32]) -> List[UInt8]:
    var empty = List[UInt8]()
    var ucn_index = List[UInt8]()
    var ucn_sub = List[UInt8]()
    if h.encrypted:
        var vdata = slice_copy(b, h.he + 4, 16)
        var vkey = slice_copy(b, h.he + 20, 16)
        unitycn_tables(ucn_index, ucn_sub, key, vdata, vkey, sb)
    var bi_off = 0
    if (h.flags & 0x80) != 0:
        bi_off = h.size - h.cs
    else:
        bi_off = h.start
    var data_begin = 0
    if (h.flags & 0x80) != 0:
        data_begin = h.start
    else:
        data_begin = h.start + h.cs
    if (h.flags & 0x200) != 0:
        data_begin = align_up(data_begin, 16)
    var out = b.copy()
    var off_plain = 0
    var boff = data_begin
    var last_end = data_begin
    var changed = 0
    var overflow = 0
    var written = 0
    var nblk = len(meta.blk_csize)
    for i in range(nblk):
        var csize = meta.blk_csize[i]
        var usize = meta.blk_usize[i]
        var bfl = meta.blk_flags[i]
        var ci = bfl & 0x3F
        var block_abs = boff
        if meta.blk_off[i] >= 0:
            block_abs = data_begin + meta.blk_off[i]
        var orig = slice_copy(b, block_abs, csize)
        var tmp = orig.copy()
        if h.encrypted and (bfl & 0x100) != 0 and ci != 0:
            ucn_decrypt(tmp, 0, csize, i, ucn_index, ucn_sub)
        var orig_pt = List[UInt8]()
        if ci == 0:
            orig_pt = tmp.copy()
        elif ci == 2 or ci == 3:
            orig_pt = lz4_decompress(tmp, 0, csize, usize)
        else:
            orig_pt = tmp.copy()
        var new_pt = slice_copy(plain, off_plain, usize)
        var end_abs = block_abs + csize
        if end_abs > last_end:
            last_end = end_abs
        if _eqb(new_pt, orig_pt):
            off_plain += usize
            if meta.blk_off[i] < 0:
                boff += csize
            continue
        changed += 1
        var stored = List[UInt8]()
        var ok = True
        if ci == 0:
            if len(new_pt) != csize:
                ok = False
            else:
                stored = new_pt.copy()
        else:
            var comp = lz4_compress_best(new_pt)
            if len(comp) <= csize:
                stored = comp.copy()
                while len(stored) < csize:
                    stored.append(0)
            else:
                var lit = try_literal_patch(tmp, new_pt)
                if len(lit) == csize:
                    stored = lit^
                else:
                    log("[repack] blk comp=" + int_to_str(len(comp)) + " csize=" + int_to_str(csize))
                    ok = False
        if not ok:
            overflow += 1
            off_plain += usize
            if meta.blk_off[i] < 0:
                boff += csize
            continue
        if h.encrypted and (bfl & 0x100) != 0 and ci != 0:
            ucn_encrypt(stored, 0, csize, i, ucn_index, ucn_sub)
        for k in range(csize):
            out[block_abs + k] = stored[k]
        written += 1
        off_plain += usize
        if meta.blk_off[i] < 0:
            boff += csize
    if changed == 0 or written == 0:
        log("  [repack] changed=" + int_to_str(changed) + " overflow=" + int_to_str(overflow) + " written=" + int_to_str(written))
        return empty^
    var target = crc32_tab(b, tab)
    var freepos = -1
    if (h.flags & 0x80) == 0 and (h.size - last_end) >= 4:
        freepos = last_end
    elif (data_begin - (bi_off + h.cs)) >= 4:
        freepos = bi_off + h.cs
    elif (h.start - h.ep) >= 4:
        freepos = h.ep
    else:
        freepos = -1
    if freepos < 0:
        log("  [repack] no freepos (size=" + int_to_str(h.size) + " last_end=" + int_to_str(last_end) + " data_begin=" + int_to_str(data_begin) + " bi_off+cs=" + int_to_str(bi_off + h.cs) + ")")
        return empty^
    if not patch_crc(out, target, freepos, tab):
        log("  [repack] patch_crc failed freepos=" + int_to_str(freepos))
        return empty^
    return out^

def ufs_rebuild(h: UFS, b: List[UInt8], meta: UFSMeta, plain: List[UInt8], key: List[UInt8], sb: List[UInt8], tab: List[UInt32], blockcap: Int, padstart: Bool) -> List[UInt8]:
    var empty = List[UInt8]()
    var ucn_index = List[UInt8]()
    var ucn_sub = List[UInt8]()
    if h.encrypted:
        var vdata = slice_copy(b, h.he + 4, 16)
        var vkey = slice_copy(b, h.he + 20, 16)
        unitycn_tables(ucn_index, ucn_sub, key, vdata, vkey, sb)
    # rechunk plaintext into 0x20000 blocks
    var nb_usize = List[Int]()
    var nb_csize = List[Int]()
    var nb_flags = List[Int]()
    var blk_bytes = List[UInt8]()
    var off = 0
    var bi = 0
    while off < len(plain):
        var n = len(plain) - off
        if n > blockcap:
            n = blockcap
        var chunk = slice_copy(plain, off, n)
        var comp = lz4_compress_best(chunk)
        var use_raw = len(comp) >= n
        var stored = List[UInt8]()
        if use_raw:
            stored = chunk^
        else:
            stored = comp^
        var flag = 0 if use_raw else 3
        if h.encrypted and flag != 0:
            ucn_encrypt(stored, 0, len(stored), bi, ucn_index, ucn_sub)
            flag = flag | 0x100
        nb_usize.append(n)
        nb_csize.append(len(stored))
        nb_flags.append(flag)
        for k in range(len(stored)):
            blk_bytes.append(stored[k])
        off += n
        bi += 1
    # build blocksinfo (uncompressed)
    var bi_bytes = List[UInt8]()
    for k in range(16):
        bi_bytes.append(meta.bi_hash[k])
    var nblk = len(nb_usize)
    bi_bytes.append(UInt8((nblk >> 24) & 0xFF))
    bi_bytes.append(UInt8((nblk >> 16) & 0xFF))
    bi_bytes.append(UInt8((nblk >> 8) & 0xFF))
    bi_bytes.append(UInt8(nblk & 0xFF))
    for i in range(nblk):
        var u = nb_usize[i]
        var csz = nb_csize[i]
        var fl = nb_flags[i]
        bi_bytes.append(UInt8((u >> 24) & 0xFF))
        bi_bytes.append(UInt8((u >> 16) & 0xFF))
        bi_bytes.append(UInt8((u >> 8) & 0xFF))
        bi_bytes.append(UInt8(u & 0xFF))
        bi_bytes.append(UInt8((csz >> 24) & 0xFF))
        bi_bytes.append(UInt8((csz >> 16) & 0xFF))
        bi_bytes.append(UInt8((csz >> 8) & 0xFF))
        bi_bytes.append(UInt8(csz & 0xFF))
        bi_bytes.append(UInt8((fl >> 8) & 0xFF))
        bi_bytes.append(UInt8(fl & 0xFF))
    var nd = len(meta.dir_off)
    bi_bytes.append(UInt8((nd >> 24) & 0xFF))
    bi_bytes.append(UInt8((nd >> 16) & 0xFF))
    bi_bytes.append(UInt8((nd >> 8) & 0xFF))
    bi_bytes.append(UInt8(nd & 0xFF))
    for i in range(nd):
        var dd = meta.dir_off[i]
        var dsz = meta.dir_size[i]
        var dfl = meta.dir_flags[i]
        for sh in [56, 48, 40, 32, 24, 16, 8, 0]:
            bi_bytes.append(UInt8((dd >> sh) & 0xFF))
        for sh in [56, 48, 40, 32, 24, 16, 8, 0]:
            bi_bytes.append(UInt8((dsz >> sh) & 0xFF))
        bi_bytes.append(UInt8((dfl >> 24) & 0xFF))
        bi_bytes.append(UInt8((dfl >> 16) & 0xFF))
        bi_bytes.append(UInt8((dfl >> 8) & 0xFF))
        bi_bytes.append(UInt8(dfl & 0xFF))
        for ch in meta.dir_path[i].bytes():
            bi_bytes.append(ch)
        bi_bytes.append(0)
    # compress blocksinfo
    var bi_hc = lz4_compress_best(bi_bytes)
    var bi_fast = lz4_compress(bi_bytes)
    var use_fast = len(bi_fast) < len(bi_hc)
    var bi_comp = List[UInt8]()
    if use_fast:
        bi_comp = bi_fast^
    else:
        bi_comp = bi_hc^
    var cslen = len(bi_comp)
    var uslen = len(bi_bytes)
    # global flags: 0x40 combined | 0x200 pad | comp=2 (lz4 blocksinfo) | enc
    var newflags = 0x40 | 3
    if padstart:
        newflags = newflags | 0x200
    if h.encrypted:
        newflags = newflags | 0x400
    # assemble
    var out = List[UInt8]()
    for k in range(h.hp):
        out.append(b[k])
    for _k in range(8):
        out.append(0)
    for sh in [24, 16, 8, 0]:
        out.append(UInt8((cslen >> sh) & 0xFF))
    for sh in [24, 16, 8, 0]:
        out.append(UInt8((uslen >> sh) & 0xFF))
    for sh in [24, 16, 8, 0]:
        out.append(UInt8((newflags >> sh) & 0xFF))
    if h.encrypted:
        for k in range(h.ep - h.he):
            out.append(b[h.he + k])
    var base_after_dec = len(out)
    while (len(out) % 16) != 0:
        out.append(0)
    for k in range(len(bi_comp)):
        out.append(bi_comp[k])
    if (newflags & 0x200) != 0:
        while (len(out) % 16) != 0:
            out.append(0)
    for k in range(len(blk_bytes)):
        out.append(blk_bytes[k])
    var actual = len(out)
    if actual > h.size:
        log("[rebuild] actual=" + int_to_str(actual) + " slot=" + int_to_str(h.size) + " over=" + int_to_str(actual - h.size) + " ci=" + int_to_str(len(bi_comp)) + " blocks=" + int_to_str(len(blk_bytes)) + " base=" + int_to_str(base_after_dec))
        return empty^
    var freepos = -1
    var trailing = h.size - actual
    if trailing >= 4:
        freepos = actual
    else:
        var paddec = align_up(base_after_dec, 16) - base_after_dec
        if paddec >= 4:
            freepos = base_after_dec
        else:
            log("[rebuild] no-freepos slot=" + int_to_str(h.size) + " actual=" + int_to_str(actual) + " bad=" + int_to_str(base_after_dec))
            return empty^
    while len(out) < h.size:
        out.append(0)
    wr_u64be(out, h.hp, UInt64(h.size))
    var target = crc32_tab(b, tab)
    if not patch_crc(out, target, freepos, tab):
        return empty^
    return out^


def selftest() -> Bool:
    var ok = True
    var tab = make_crc_table()
    # CRC32 of "123456789" == 0xCBF43926
    var msg = String("123456789")
    var dl = List[UInt8]()
    for x in msg.bytes():
        dl.append(x)
    if crc32_tab(dl, tab) != UInt32(0xCBF43926):
        log("FAIL crc32")
        ok = False
    else:
        log("PASS crc32")
    # patch_crc roundtrip
    var buf = List[UInt8]()
    for i in range(200):
        buf.append(UInt8((i * 7 + 3) & 0xFF))
    var target = crc32_tab(buf, tab)
    buf[50] = buf[50] ^ UInt8(0x55)
    var pos = 120
    if patch_crc(buf, target, pos, tab):
        log("PASS patch_crc")
    else:
        log("FAIL patch_crc")
        ok = False
    # lz4 roundtrip
    var src = List[UInt8]()
    for i in range(5000):
        src.append(UInt8(((i // 7) * 13 + i) & 0xFF))
    var comp = lz4_compress(src)
    var dec = lz4_decompress(comp, 0, len(comp), len(src))
    var same = len(dec) == len(src)
    if same:
        for i in range(len(src)):
            if dec[i] != src[i]:
                same = False
                break
    if same:
        log("PASS lz4 roundtrip (orig=" + int_to_str(len(src)) + " comp=" + int_to_str(len(comp)) + ")")
    else:
        log("FAIL lz4 roundtrip")
        ok = False
    # AES-128 FIPS-197
    var sb = aes_make_sbox()
    var akey = List[UInt8]()
    var apt = List[UInt8]()
    for i in range(16):
        akey.append(UInt8(i))
        apt.append(UInt8(i * 0x11))
    var expect = List[UInt8]()
    expect.append(UInt8(0x69)); expect.append(UInt8(0xc4)); expect.append(UInt8(0xe0)); expect.append(UInt8(0xd8))
    expect.append(UInt8(0x6a)); expect.append(UInt8(0x7b)); expect.append(UInt8(0x04)); expect.append(UInt8(0x30))
    expect.append(UInt8(0xd8)); expect.append(UInt8(0xcd)); expect.append(UInt8(0xb7)); expect.append(UInt8(0x80))
    expect.append(UInt8(0x70)); expect.append(UInt8(0xb4)); expect.append(UInt8(0xc5)); expect.append(UInt8(0x5a))
    var act = aes_encrypt(aes_expand(akey, sb), apt, sb)
    var aesok = True
    for i in range(16):
        if act[i] != expect[i]:
            aesok = False
    if aesok:
        log("PASS aes128 FIPS-197")
    else:
        log("FAIL aes128 FIPS-197")
        ok = False
    # UnityCN token-aware encrypt/decrypt roundtrip
    var idxT = List[UInt8](length=16, fill=0)
    var subT = List[UInt8](length=16, fill=0)
    for i in range(16):
        idxT[i] = UInt8((i * 7 + 3) % 16)
        subT[i] = UInt8((i * 5 + 1) % 16)
    var payload = List[UInt8]()
    for i in range(3000):
        payload.append(UInt8(((i // 3) * 11 + i * 2) & 0xFF))
    var block = lz4_compress(payload)
    var encb = block.copy()
    ucn_encrypt(encb, 0, len(encb), 0, idxT, subT)
    ucn_decrypt(encb, 0, len(encb), 0, idxT, subT)
    var ucnok = len(encb) == len(block)
    if ucnok:
        for i in range(len(block)):
            if encb[i] != block[i]:
                ucnok = False
                break
    if ucnok:
        log("PASS unitycn roundtrip")
    else:
        log("FAIL unitycn roundtrip")
        ok = False
    return ok

def hex_to_bytes(s: String) -> List[UInt8]:
    var r = List[UInt8]()
    var hi = -1
    for ch in s.bytes():
        var c = Int(ch)
        var v = -1
        if c >= 48 and c <= 57:
            v = c - 48
        elif c >= 97 and c <= 102:
            v = c - 87
        elif c >= 65 and c <= 70:
            v = c - 55
        if v >= 0:
            if hi < 0:
                hi = v
            else:
                r.append(UInt8((hi << 4) | v))
                hi = -1
    return r^

def is_unityfs_at(data: List[UInt8], p: Int) -> Bool:
    if p + 8 > len(data):
        return False
    if data[p] != 85 or data[p+1] != 110 or data[p+2] != 105 or data[p+3] != 116:
        return False
    if data[p+4] != 121 or data[p+5] != 70 or data[p+6] != 83 or data[p+7] != 0:
        return False
    return True


# ============================================================
#  autopatch: version-independent scan-and-patch (memory-safe, per-segment)
#  - walk segments by offset (only read the current segment buffer)
#  - non-hit segments: decrypt blocksInfo + decompress only the metadata
#    prefix block(s); skip WITHOUT full decompression
#  - hit segments: full decrypt -> patch TypeTree fields -> 128KB LZ4HC-12
#    repack + UnityCN re-encrypt -> rebuild blocksInfo -> fit back into the
#    original slot (skip if over) -> per-segment CRC32 balance
#  - whole file CRC32 must stay identical (else rollback)
# ============================================================

def find_bytes(b: List[UInt8], pat: List[UInt8]) -> Bool:
    var n = len(b)
    var m = len(pat)
    if m == 0 or n < m:
        return False
    var i = 0
    while i + m <= n:
        var ok = True
        var j = 0
        while j < m:
            if b[i + j] != pat[j]:
                ok = False
                break
            j += 1
        if ok:
            return True
        i += 1
    return False

def _namepat(s: String) -> List[UInt8]:
    var r = List[UInt8]()
    for ch in s.bytes():
        r.append(ch)
    return r^

def str_of(v: List[UInt8]) -> String:
    return String(unsafe_from_utf8=Span(unsafe_ptr=v.unsafe_ptr(), length=len(v)))

# ---------------- POSIX IO wrappers ----------------
def open_ro(path: String) -> Int32:
    var p = path
    return external_call["open", Int32](p.as_c_string_span(), Int32(0), Int32(0))

def open_rw(path: String) -> Int32:
    var p = path
    return external_call["open", Int32](p.as_c_string_span(), Int32(2), Int32(0))

def open_create(path: String) -> Int32:
    var p = path
    return external_call["open", Int32](p.as_c_string_span(), Int32(577), Int32(420))

def close_fd(fd: Int32):
    _ = external_call["close", Int32](fd)

def seek_set(fd: Int32, off: Int64) -> Int64:
    return external_call["lseek", Int64](fd, off, Int32(0))

def seek_end(fd: Int32) -> Int64:
    return external_call["lseek", Int64](fd, Int64(0), Int32(2))

def write_all_fd(fd: Int32, buf: List[UInt8], n: Int) -> Bool:
    var off = 0
    var base = buf.unsafe_ptr()
    while off < n:
        var w = external_call["write", Int64](fd, base.unsafe_offset(off), UInt64(n - off))
        if w <= 0:
            return False
        off += Int(w)
    return True

def read_at(fd: Int32, off: Int, n: Int) -> List[UInt8]:
    var out = List[UInt8](length=n, fill=0)
    if n <= 0:
        return out^
    _ = seek_set(fd, Int64(off))
    var got = 0
    var base = out.unsafe_ptr()
    while got < n:
        var r = external_call["read", Int64](fd, base.unsafe_offset(got), UInt64(n - got))
        if r <= 0:
            break
        got += Int(r)
    return out^

def write_at(fd: Int32, off: Int, buf: List[UInt8]) -> Bool:
    if seek_set(fd, Int64(off)) != Int64(off):
        return False
    return write_all_fd(fd, buf, len(buf))

def crc32_fd(fd: Int32, tab: List[UInt32]) -> UInt32:
    _ = seek_set(fd, Int64(0))
    var c: UInt32 = 0xFFFFFFFF
    var buf = List[UInt8](length=65536, fill=0)
    var base = buf.unsafe_ptr()
    while True:
        var n = external_call["read", Int64](fd, base, UInt64(65536))
        if n <= 0:
            break
        var nn = Int(n)
        for i in range(nn):
            c = (c >> 8) ^ tab[Int((c ^ UInt32(base[unsafe_offset=i])) & UInt32(0xFF))]
    return c ^ 0xFFFFFFFF

def copy_file(src: String, dst: String) -> Bool:
    var sfd = open_ro(src)
    if sfd < 0:
        return False
    var dfd = open_create(dst)
    if dfd < 0:
        close_fd(sfd)
        return False
    var buf = List[UInt8](length=65536, fill=0)
    var base = buf.unsafe_ptr()
    var ok = True
    while True:
        var n = external_call["read", Int64](sfd, base, UInt64(65536))
        if n < 0:
            ok = False
            break
        if n == 0:
            break
        if not write_all_fd(dfd, buf, Int(n)):
            ok = False
            break
    close_fd(sfd)
    close_fd(dfd)
    return ok

def sanitize(p: String) -> String:
    var out = List[UInt8]()
    for ch in p.bytes():
        if ch == 47 or ch == 32:
            out.append(UInt8(95))
        else:
            out.append(ch)
    return String(unsafe_from_utf8=Span(unsafe_ptr=out.unsafe_ptr(), length=len(out)))

def make_dirs_p(path: String):
    var acc = List[UInt8]()
    for ch in path.bytes():
        acc.append(ch)
        if ch == 47 and len(acc) > 1:
            var sub = String(unsafe_from_utf8=Span(unsafe_ptr=acc.unsafe_ptr(), length=len(acc)))
            _ = external_call["mkdir", Int32](sub.as_c_string_span(), Int32(493))
    var full = String(unsafe_from_utf8=Span(unsafe_ptr=acc.unsafe_ptr(), length=len(acc)))
    _ = external_call["mkdir", Int32](full.as_c_string_span(), Int32(493))

def file_exists2(path: String) -> Bool:
    var fd = open_ro(path)
    if fd < 0:
        return False
    close_fd(fd)
    return True

def backup_bundle(bundle: String) -> String:
    var dir = String("/data/adb/nofog/backup")
    make_dirs_p(dir)
    var dest = dir + String("/") + sanitize(bundle)
    if not file_exists2(dest):
        if copy_file(bundle, dest):
            log("backup -> " + dest)
        else:
            log("WARN backup failed: " + dest)
    return dest^

# ---------------- field-name patterns ----------------
def make_pats() -> List[List[UInt8]]:
    var names = List[String]()
    names.append(String("void_distance"))
    names.append(String("hide_distance"))
    names.append(String("void_npc_distance"))
    names.append(String("void_npc_radius"))
    names.append(String("voidNpcRadius"))
    names.append(String("void_start_angle"))
    names.append(String("void_npc_angle"))
    names.append(String("void_start_angle_mount"))
    names.append(String("void_max_angle"))
    names.append(String("void_max_angle_mount"))
    names.append(String("void_coefficient"))
    names.append(String("hidenFx"))
    var pats = List[List[UInt8]]()
    for i in range(len(names)):
        pats.append(_namepat(names[i]))
    return pats^

# ---------------- hit detection (metadata-prefix only) ----------------
def seg_has_target(seg: List[UInt8], key: List[UInt8], sb: List[UInt8], pats: List[List[UInt8]]) -> Bool:
    var h = parse_ufs(seg)
    if not h.ok:
        return False
    var meta = UFSMeta()
    # cap 1 MiB of decompressed metadata prefix; stops early, never full-decompresses big segments
    var pre = ufs_extract(meta, h, seg, key, sb, 1048576)
    if not meta.ok:
        return False
    for i in range(len(pats)):
        if find_bytes(pre, pats[i]):
            return True
    return False

struct APStat:
    var changed: Int
    var replaced: Int
    var overflow: Int
    var failed: Int
    def __init__(out self):
        self.changed = 0
        self.replaced = 0
        self.overflow = 0
        self.failed = 0

def autopatch_file(bundle: String, key: List[UInt8], sb: List[UInt8], tab: List[UInt32], pats: List[List[UInt8]]) -> APStat:
    var st = APStat()
    var fd0 = open_ro(bundle)
    if fd0 < 0:
        log("ERR open: " + bundle)
        st.failed = 1
        return st^
    var fsize = Int(seek_end(fd0))
    if fsize <= 0:
        close_fd(fd0)
        st.failed = 1
        return st^
    var pre = crc32_fd(fd0, tab)
    close_fd(fd0)

    # walk segments reading only small headers
    var sp = List[Int]()
    var ss = List[Int]()
    var walkfd = open_ro(bundle)
    var p = 0
    while p + 32 <= fsize:
        var hn = 512
        if p + hn > fsize:
            hn = fsize - p
        var hbuf = read_at(walkfd, p, hn)
        var hh = parse_ufs(hbuf)
        if not hh.ok or hh.size <= 0 or p + hh.size > fsize:
            break
        sp.append(p)
        ss.append(hh.size)
        p += hh.size
    close_fd(walkfd)
    if len(sp) == 0:
        log("skip (no UnityFS): " + bundle)
        return st^

    var bak = backup_bundle(bundle)
    var have_bak = file_exists2(bak)

    var fd = open_rw(bundle)
    if fd < 0:
        log("ERR open rw: " + bundle)
        st.failed = 1
        return st^

    for si in range(len(sp)):
        var off = sp[si]
        var sz = ss[si]
        var seg = read_at(fd, off, sz)
        if not seg_has_target(seg, key, sb, pats):
            continue
        st.changed += 1
        var h = parse_ufs(seg)
        var meta = UFSMeta()
        var plain = ufs_extract(meta, h, seg, key, sb, 0)
        if not meta.ok:
            st.failed += 1
            continue
        var patched = 0
        var comm = make_common_buf()
        for di in range(len(meta.dir_off)):
            patched += patch_sf(plain, meta.dir_off[di], meta.dir_size[di], sb, comm)
        if patched == 0:
            continue
        var newseg = ufs_rebuild(h, seg, meta, plain, key, sb, tab, 131072, True)
        if len(newseg) != sz:
            newseg = ufs_rebuild(h, seg, meta, plain, key, sb, tab, 1048576, True)
        if len(newseg) != sz:
            # last resort: drop BlockInfoNeedPaddingAtStart so an unaligned blocksInfo
            # length doesn't cost a 16-byte pad (reader honors the flag either way)
            newseg = ufs_rebuild(h, seg, meta, plain, key, sb, tab, 1048576, False)
        if len(newseg) != sz:
            st.overflow += 1
            log("  seg overflow off=" + int_to_str(off) + " size=" + int_to_str(sz))
            continue
        if not write_at(fd, off, newseg):
            st.failed += 1
            continue
        st.replaced += 1
    close_fd(fd)

    if st.replaced == 0:
        log("file " + bundle + ": changed=" + int_to_str(st.changed) + " replaced=0 overflow=" + int_to_str(st.overflow) + " failed=" + int_to_str(st.failed))
        return st^

    var vfd = open_ro(bundle)
    var post = crc32_fd(vfd, tab)
    close_fd(vfd)
    if post != pre:
        log("ERR file CRC mismatch -> rollback: " + bundle)
        if have_bak:
            if copy_file(bak, bundle):
                log("rollback -> " + bundle)
        st.failed += 1
        st.replaced = 0
        return st^
    log("file " + bundle + ": changed=" + int_to_str(st.changed) + " replaced=" + int_to_str(st.replaced) + " overflow=" + int_to_str(st.overflow) + " failed=" + int_to_str(st.failed) + " crc_ok=1")
    return st^

def builtin_key(s: Int) -> List[UInt8]:
    # 构建期由 -D M0..M15 注入“掩码异或后的字节”（由 .env 计算），源码不含密钥。
    # 掩码写成 base*s/s（运行时=base），s 为运行时值 → 阻止编译期把真实密钥折叠成常量。
    var out = List[UInt8](length=16, fill=0)
    out[0] = UInt8(get_defined_int["M0"]()) ^ UInt8(((((0 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[1] = UInt8(get_defined_int["M1"]()) ^ UInt8(((((1 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[2] = UInt8(get_defined_int["M2"]()) ^ UInt8(((((2 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[3] = UInt8(get_defined_int["M3"]()) ^ UInt8(((((3 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[4] = UInt8(get_defined_int["M4"]()) ^ UInt8(((((4 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[5] = UInt8(get_defined_int["M5"]()) ^ UInt8(((((5 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[6] = UInt8(get_defined_int["M6"]()) ^ UInt8(((((6 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[7] = UInt8(get_defined_int["M7"]()) ^ UInt8(((((7 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[8] = UInt8(get_defined_int["M8"]()) ^ UInt8(((((8 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[9] = UInt8(get_defined_int["M9"]()) ^ UInt8(((((9 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[10] = UInt8(get_defined_int["M10"]()) ^ UInt8(((((10 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[11] = UInt8(get_defined_int["M11"]()) ^ UInt8(((((11 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[12] = UInt8(get_defined_int["M12"]()) ^ UInt8(((((12 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[13] = UInt8(get_defined_int["M13"]()) ^ UInt8(((((13 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[14] = UInt8(get_defined_int["M14"]()) ^ UInt8(((((14 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    out[15] = UInt8(get_defined_int["M15"]()) ^ UInt8(((((15 * 0x1D + 0x5A) & 0xFF) * s) / s) & 0xFF)
    return out^


def run_autopatch(keyhex: String, rootdir: String) -> Int32:
    var key = builtin_key(Int(rootdir.byte_length()) | 1)
    if keyhex.byte_length() == 32:
        var kh = hex_to_bytes(keyhex)
        if len(kh) == 16:
            key = kh^
    if len(key) != 16:
        log("ERR key init failed")
        return 2
    var sb = aes_make_sbox()
    var tab = make_crc_table()
    var pats = make_pats()
    var cap = 1048576
    var lb = List[UInt8](length=cap, fill=0)
    var rd = rootdir
    var rr = external_call["nofog_find_r", Int64](rd.as_c_string_span(), lb.unsafe_ptr(), Int64(cap))
    if rr < 0:
        log("ERR dir missing or too many *.r: " + rootdir)
        return 2
    var n = Int(rr)
    log("autopatch: root=" + rootdir + " bytes=" + int_to_str(n))
    var files = 0
    var tc = 0
    var tr = 0
    var to = 0
    var tf = 0
    var cur = List[UInt8]()
    var k = 0
    while k <= n:
        var c: UInt8 = 10
        if k < n:
            c = lb[k]
        if c == 10:
            if len(cur) > 0:
                var path = str_of(cur)
                files += 1
                var st = autopatch_file(path, key, sb, tab, pats)
                tc += st.changed
                tr += st.replaced
                to += st.overflow
                tf += st.failed
                cur = List[UInt8]()
        else:
            cur.append(c)
        k += 1
    log("AUTOPATCH files=" + int_to_str(files) + " changed_segs=" + int_to_str(tc) + " replaced=" + int_to_str(tr) + " overflow=" + int_to_str(to) + " failed=" + int_to_str(tf))
    return Int32(0 if tf == 0 else 2)
