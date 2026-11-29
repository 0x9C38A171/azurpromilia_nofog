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

