from std.ffi import external_call
from autopatch import run_autopatch

# ============================================================
#  nofog.mojo  --  Azur Promilia (CN / com.manjuu.promilia)
#  Device-side module core: apply precomputed NoFog patch packs (NFP1).
#
#  Design (see lead spec):
#    - NO on-device decryption / recompression / re-encryption.
#    - All heavy work (decrypt -> patch void fields -> LZ4HC-12 repack ->
#      UnityCN re-encrypt -> per-segment CRC balance) is precomputed on PC
#      by Python (packtool.py build_pack) into a per-bundle ".nfp" pack.
#    - This binary only seek+write the recorded byte ranges back into the
#      target .r bundle, streaming with a fixed 64 KiB buffer (memory tiny,
#      speed bounded by disk I/O). Backup first, verify whole-file CRC32
#      unchanged, rollback on mismatch.
#
#  CLI:
#    nofog selftest
#    nofog applypack <bundle.r> <file.nfp>
#    nofog applylist <manifest>          (manifest: bundle_path<TAB>nfp_path)
# ============================================================

# ---------------- logging (fd 2) ----------------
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

def hex_u32(v: UInt32) -> String:
    var dbytes = List[UInt8]()
    for ch in String("0123456789abcdef").bytes():
        dbytes.append(ch)
    var out = List[UInt8]()
    var k = 28
    while k >= 0:
        var nib = Int((v >> UInt32(k)) & UInt32(0xF))
        out.append(dbytes[nib])
        k -= 4
    return String(unsafe_from_utf8=Span(unsafe_ptr=out.unsafe_ptr(), length=len(out)))

# ---------------- little-endian readers ----------------
def rd_u32le(b: List[UInt8], o: Int) -> UInt32:
    return UInt32(b[o]) | (UInt32(b[o+1]) << 8) | (UInt32(b[o+2]) << 16) | (UInt32(b[o+3]) << 24)

def rd_u64le(b: List[UInt8], o: Int) -> UInt64:
    var lo = UInt64(rd_u32le(b, o))
    var hi = UInt64(rd_u32le(b, o + 4))
    return (hi << 32) | lo

# ---------------- file IO (POSIX via external_call) ----------------
def open_ro(path: String) -> Int32:
    var p = path
    return external_call["open", Int32](p.as_c_string_span(), Int32(0), Int32(0))

def open_rw(path: String) -> Int32:
    var p = path
    return external_call["open", Int32](p.as_c_string_span(), Int32(2), Int32(0))

def open_create(path: String) -> Int32:
    # O_WRONLY(1)|O_CREAT(64)|O_TRUNC(512)=577, mode 0644=420
    var p = path
    return external_call["open", Int32](p.as_c_string_span(), Int32(577), Int32(420))

def close_fd(fd: Int32):
    _ = external_call["close", Int32](fd)

def seek_set(fd: Int32, off: Int64) -> Int64:
    return external_call["lseek", Int64](fd, off, Int32(0))  # SEEK_SET

def seek_end(fd: Int32) -> Int64:
    return external_call["lseek", Int64](fd, Int64(0), Int32(2))  # SEEK_END

def read_exact(fd: Int32, buf: List[UInt8], n: Int) -> Bool:
    var got = 0
    var base = buf.unsafe_ptr()
    while got < n:
        var r = external_call["read", Int64](fd, base.unsafe_offset(got), UInt64(n - got))
        if r <= 0:
            return False
        got += Int(r)
    return True

def read_up_to(fd: Int32, buf: List[UInt8], n: Int) -> Int:
    var got = 0
    var base = buf.unsafe_ptr()
    while got < n:
        var r = external_call["read", Int64](fd, base.unsafe_offset(got), UInt64(n - got))
        if r <= 0:
            break
        got += Int(r)
    return got

def write_all_fd(fd: Int32, buf: List[UInt8], n: Int) -> Bool:
    var off = 0
    var base = buf.unsafe_ptr()
    while off < n:
        var w = external_call["write", Int64](fd, base.unsafe_offset(off), UInt64(n - off))
        if w <= 0:
            return False
        off += Int(w)
    return True

def file_exists(path: String) -> Bool:
    var fd = open_ro(path)
    if fd < 0:
        return False
    close_fd(fd)
    return True

def make_dirs_p(path: String):
    var acc = List[UInt8]()
    for ch in path.bytes():
        acc.append(ch)
        if ch == 47 and len(acc) > 1:  # '/'
            var sub = String(unsafe_from_utf8=Span(unsafe_ptr=acc.unsafe_ptr(), length=len(acc)))
            _ = external_call["mkdir", Int32](sub.as_c_string_span(), Int32(493))
    var full = String(unsafe_from_utf8=Span(unsafe_ptr=acc.unsafe_ptr(), length=len(acc)))
    _ = external_call["mkdir", Int32](full.as_c_string_span(), Int32(493))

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

# ---------------- CRC32 (streaming over fd) ----------------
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

# ---------------- path sanitize (for backup filename) ----------------
def sanitize(p: String) -> String:
    var out = List[UInt8]()
    for ch in p.bytes():
        if ch == 47 or ch == 32:  # '/' or ' '
            out.append(UInt8(95))  # '_'
        else:
            out.append(ch)
    return String(unsafe_from_utf8=Span(unsafe_ptr=out.unsafe_ptr(), length=len(out)))

def str_range(b: List[UInt8], a: Int, e: Int) -> String:
    var out = List[UInt8]()
    for i in range(a, e):
        out.append(b[i])
    return String(unsafe_from_utf8=Span(unsafe_ptr=out.unsafe_ptr(), length=len(out)))

# ---------------- backup ----------------
def backup_bundle(bundle: String) -> String:
    var dir = String("/data/adb/nofog/backup")
    make_dirs_p(dir)
    var dest = dir + String("/") + sanitize(bundle)
    if not file_exists(dest):
        if copy_file(bundle, dest):
            log("backup -> " + dest)
        else:
            log("WARN backup failed: " + dest)
    return dest^

# ============================================================
#  applypack: seek+write NFP1 records into bundle (streaming)
# ============================================================
def applypack(bundle: String, nfppath: String) -> Int:
    var nfd = open_ro(nfppath)
    if nfd < 0:
        log("ERR cannot open nfp: " + nfppath)
        return 2

    # ---- NFP1 v2 header (24B): magic(4) count(u32) orig_size(u64) orig_crc32(u32) fmtver(u32) ----
    var hdr = List[UInt8](length=24, fill=0)
    var got = read_up_to(nfd, hdr, 24)
    if got < 4 or not (hdr[0] == 78 and hdr[1] == 70 and hdr[2] == 80 and hdr[3] == 49):  # 'NFP1'
        log("ERR bad/short nfp magic: " + nfppath)
        close_fd(nfd)
        return 2
    if got < 24:
        log("version-mismatch skip (short header): " + bundle)
        close_fd(nfd)
        return 3
    var count = Int(rd_u32le(hdr, 4))
    var orig_size = Int(rd_u64le(hdr, 8))
    var orig_crc = rd_u32le(hdr, 16)
    var fmtver = rd_u32le(hdr, 20)
    if fmtver != UInt32(2):
        log("version-mismatch skip (fmt=" + int_to_str(Int(fmtver)) + "): " + bundle)
        close_fd(nfd)
        return 3

    var tab = make_crc_table()

    # ---- bundle size + pre-apply whole-file CRC32 ----
    var bfd0 = open_ro(bundle)
    if bfd0 < 0:
        log("ERR cannot open bundle: " + bundle)
        close_fd(nfd)
        return 2
    var fsize = seek_end(bfd0)
    if fsize <= 0:
        log("ERR empty bundle")
        close_fd(bfd0)
        close_fd(nfd)
        return 2
    var pre = crc32_fd(bfd0, tab)
    close_fd(bfd0)
    if Int(fsize) != orig_size or pre != orig_crc:
        log("version-mismatch skip (size/crc): " + bundle)
        close_fd(nfd)
        return 3

    if count == 0:
        log("applypack: 0 records (no-op): " + bundle)
        close_fd(nfd)
        return 0

    # ---- backup (best effort; needed for rollback) ----
    var bak = backup_bundle(bundle)
    var have_bak = file_exists(bak)

    # ---- apply records (streamed) ----
    var bfd = open_rw(bundle)
    if bfd < 0:
        log("ERR cannot open bundle rw: " + bundle)
        close_fd(nfd)
        return 2

    var rec = List[UInt8](length=12, fill=0)
    var buf = List[UInt8](length=65536, fill=0)
    var written: Int = 0
    var ok = True
    for _r in range(count):
        if not read_exact(nfd, rec, 12):
            ok = False
            break
        var off = Int(rd_u64le(rec, 0))
        var sz = Int(rd_u32le(rec, 8))
        if off < 0 or sz < 0 or Int64(off) + Int64(sz) > fsize:
            log("ERR record out of range off=" + int_to_str(off) + " size=" + int_to_str(sz))
            ok = False
            break
        if seek_set(bfd, Int64(off)) != Int64(off):
            ok = False
            break
        var rem = sz
        while rem > 0:
            var chunk = rem
            if chunk > 65536:
                chunk = 65536
            if not read_exact(nfd, buf, chunk):
                ok = False
                break
            if not write_all_fd(bfd, buf, chunk):
                ok = False
                break
            rem -= chunk
        if not ok:
            break
        written += 1
    close_fd(bfd)
    close_fd(nfd)

    if not ok:
        log("ERR applypack aborted after " + int_to_str(written) + "/" + int_to_str(count) + " records")
        if have_bak:
            if copy_file(bak, bundle):
                log("rollback -> " + bundle)
        return 2

    # ---- verify whole-file CRC32 unchanged ----
    var vfd = open_ro(bundle)
    var post = crc32_fd(vfd, tab)
    close_fd(vfd)
    if post != pre:
        log("ERR CRC mismatch pre=" + hex_u32(pre) + " post=" + hex_u32(post))
        if have_bak:
            if copy_file(bak, bundle):
                log("rollback -> " + bundle)
        return 2

    log("applypack ok: " + bundle + " records=" + int_to_str(count) + " crc=" + hex_u32(post))
    return 0

# ============================================================
#  applylist: manifest with "bundle_path<TAB>nfp_path" per line
# ============================================================
def read_all(path: String) -> List[UInt8]:
    var p = path
    var fd = external_call["open", Int32](p.as_c_string_span(), Int32(0), Int32(0))
    var out = List[UInt8]()
    if fd < 0:
        return out^
    var chunk = List[UInt8](length=65536, fill=0)
    while True:
        var n = external_call["read", Int64](fd, chunk.unsafe_ptr(), UInt64(65536))
        if n <= 0:
            break
        var nn = Int(n)
        for k in range(nn):
            out.append(chunk[k])
    close_fd(fd)
    return out^

def applylist(manifest: String) -> Int32:
    var data = read_all(manifest)
    if len(data) == 0:
        log("ERR empty/missing manifest: " + manifest)
        return 2
    var ok = 0
    var fail = 0
    var skip = 0
    var cur = List[UInt8]()
    var k = 0
    var n = len(data)
    while k <= n:
        var c: UInt8 = 10
        if k < n:
            c = data[k]
        if c == 10:
            var endlen = len(cur)
            if endlen > 0 and cur[endlen - 1] == 13:  # trim trailing CR
                endlen -= 1
            if endlen > 0:
                var tabpos = -1
                for j in range(endlen):
                    if cur[j] == 9:  # '\t'
                        tabpos = j
                        break
                if tabpos > 0 and tabpos < endlen - 1:
                    var bundle = str_range(cur, 0, tabpos)
                    var nfp = str_range(cur, tabpos + 1, endlen)
                    if file_exists(bundle) and file_exists(nfp):
                        var rc = applypack(bundle, nfp)
                        if rc == 0:
                            ok += 1
                        elif rc == 3:
                            skip += 1
                        else:
                            fail += 1
                    else:
                        skip += 1
                        log("skip (missing): " + bundle)
                else:
                    skip += 1
                    log("skip (bad line)")
            cur = List[UInt8]()
        else:
            cur.append(c)
        k += 1
    log("APPLYLIST ok=" + int_to_str(ok) + " fail=" + int_to_str(fail) + " skip=" + int_to_str(skip))
    return Int32(0 if fail == 0 else 2)

# ============================================================
#  selftest (pure computation, no external files)
# ============================================================
def nfp_apply_mem(orig: List[UInt8], pack: List[UInt8]) -> List[UInt8]:
    var out = orig.copy()
    if len(pack) < 24:
        return out^
    if not (pack[0] == 78 and pack[1] == 70 and pack[2] == 80 and pack[3] == 49):
        return out^
    var cnt = Int(rd_u32le(pack, 4))
    var q = 24
    for _ in range(cnt):
        if q + 12 > len(pack):
            break
        var off = Int(rd_u64le(pack, q))
        var sz = Int(rd_u32le(pack, q + 8))
        q += 12
        if q + sz > len(pack):
            break
        for j in range(sz):
            out[off + j] = pack[q + j]
        q += sz
    return out^

def selftest() -> Bool:
    var ok = True
    var tab = make_crc_table()

    # CRC32("123456789") == 0xCBF43926
    var dl = List[UInt8]()
    for x in String("123456789").bytes():
        dl.append(x)
    var c: UInt32 = 0xFFFFFFFF
    for i in range(len(dl)):
        c = (c >> 8) ^ tab[Int((c ^ UInt32(dl[i])) & UInt32(0xFF))]
    c = c ^ 0xFFFFFFFF
    if c != UInt32(0xCBF43926):
        log("FAIL crc32")
        ok = False
    else:
        log("PASS crc32")

    # LE readers
    var lb = List[UInt8]()
    lb.append(UInt8(0x78)); lb.append(UInt8(0x56)); lb.append(UInt8(0x34)); lb.append(UInt8(0x12))
    if rd_u32le(lb, 0) != UInt32(0x12345678):
        log("FAIL rd_u32le")
        ok = False
    else:
        log("PASS rd_u32le")
    var l64 = List[UInt8](length=8, fill=0)
    l64[0] = UInt8(0x88); l64[1] = UInt8(0x77); l64[2] = UInt8(0x66); l64[3] = UInt8(0x55)
    l64[4] = UInt8(0x44); l64[5] = UInt8(0x33); l64[6] = UInt8(0x22); l64[7] = UInt8(0x11)
    if rd_u64le(l64, 0) != UInt64(0x1122334455667788):
        log("FAIL rd_u64le")
        ok = False
    else:
        log("PASS rd_u64le")

    # NFP1 in-memory apply: synthetic pack roundtrip
    var orig = List[UInt8](length=100, fill=7)
    var pack = List[UInt8]()
    pack.append(78); pack.append(70); pack.append(80); pack.append(49)  # NFP1
    pack.append(2); pack.append(0); pack.append(0); pack.append(0)       # count=2
    for s in [0, 8, 16, 24, 32, 40, 48, 56]:                              # orig_size=100 (u64)
        pack.append(UInt8((100 >> s) & 0xFF))
    pack.append(0); pack.append(0); pack.append(0); pack.append(0)       # orig_crc32
    pack.append(2); pack.append(0); pack.append(0); pack.append(0)       # fmtver=2
    # rec0: off=10, size=5
    var o0 = 10
    for s in [0, 8, 16, 24, 32, 40, 48, 56]:
        pack.append(UInt8((o0 >> s) & 0xFF))
    pack.append(5); pack.append(0); pack.append(0); pack.append(0)
    for i in range(5):
        pack.append(UInt8(0xA0 + i))
    # rec1: off=50, size=2
    var o1 = 50
    for s in [0, 8, 16, 24, 32, 40, 48, 56]:
        pack.append(UInt8((o1 >> s) & 0xFF))
    pack.append(2); pack.append(0); pack.append(0); pack.append(0)
    pack.append(0x11); pack.append(0x22)
    var applied = nfp_apply_mem(orig, pack)
    var nfpok = len(applied) == 100
    if nfpok:
        for i in range(5):
            if applied[10 + i] != UInt8(0xA0 + i):
                nfpok = False
        if applied[50] != 0x11 or applied[51] != 0x22:
            nfpok = False
        if applied[0] != 7 or applied[99] != 7:
            nfpok = False
    if nfpok:
        log("PASS nfp1 roundtrip")
    else:
        log("FAIL nfp1 roundtrip")
        ok = False

    return ok

def run_selftest():
    log("== nofog selftest ==")
    var r = String("FAIL")
    if selftest():
        r = String("PASS")
    log("== selftest " + r + " ==")

# ============================================================
#  dispatch / entry point
# ============================================================
def dispatch(args: List[String]) -> Int32:
    var cmd = String("")
    if len(args) > 1:
        cmd = args[1]
    if cmd == String("selftest") or len(args) <= 1:
        run_selftest()
        return 0
    elif cmd == String("applypack") and len(args) >= 4:
        return Int32(applypack(args[2], args[3]))
    elif cmd == String("applylist") and len(args) >= 3:
        return applylist(args[2])
    elif cmd == String("autopatch") and len(args) >= 3:
        if len(args) >= 4:
            return run_autopatch(args[2], args[3])
        else:
            return run_autopatch(String(""), args[2])
    else:
        log("usage:")
        log("  nofog selftest")
        log("  nofog applypack <bundle.r> <file.nfp>")
        log("  nofog applylist <manifest>")
        log("  nofog autopatch <rootdir>")
        return 1

@export("nofog_main")
def nofog_main(p: UnsafePointer[UInt8, MutUntrackedOrigin], n: Int64) abi("C") -> Int32:
    # arguments joined by '\n' (constructed by the C launcher)
    var args = List[String]()
    var cur = List[UInt8]()
    for i in range(Int(n)):
        var c = p[i]
        if c == 10:
            var sp = Span(unsafe_ptr=cur.unsafe_ptr(), length=len(cur))
            args.append(String(unsafe_from_utf8=sp))
            cur = List[UInt8]()
        else:
            cur.append(c)
    if len(cur) > 0:
        var sp2 = Span(unsafe_ptr=cur.unsafe_ptr(), length=len(cur))
        args.append(String(unsafe_from_utf8=sp2))
    return dispatch(args)
