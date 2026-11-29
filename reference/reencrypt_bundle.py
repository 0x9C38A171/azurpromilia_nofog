# -*- coding: utf-8 -*-
"""把未加密的 UnityFS bundle 重新套回原包的加密信封（UnityCN / Manjuu 变体）。

- `encrypt_lz4`: 对单个 LZ4 块做 nibble 置换加密（与官方一致）。
- `wrap`: 把 UnityPy 保存出来的无加密 bundle，重新按原包的加密头/参数加密。
"""
import struct
from UnityPy.streams import EndianBinaryReader
from UnityPy.helpers import CompressionHelper
from UnityPy.helpers import ArchiveStorageManager as asm


def encrypt_lz4(data, index, dec):
    plain = bytes(data)
    out = bytearray(data)
    inv = [0] * 16
    for i, n in enumerate(dec.index):
        inv[n] = i

    def byte(pos, idx):
        sub = dec.substitute
        b = sub[((idx >> 2) & 3) + 4] + sub[idx & 3] + sub[((idx >> 4) & 3) + 8] + sub[((idx % 256) >> 6) + 12]
        v = plain[pos]
        out[pos] = inv[((v >> 4) + b) & 15] * 16 + inv[((v & 15) + b) & 15]
        return v, pos + 1, idx + 1

    offset = 0
    while offset < len(plain):
        idx = index
        token, pos, idx = byte(offset, idx)
        high = token >> 4
        low = token & 15
        if high == 15:
            v = 255
            while v == 255:
                v, pos, idx = byte(pos, idx)
                high += v
        pos += high
        if pos < len(plain):
            _, pos, idx = byte(pos, idx)
            _, pos, idx = byte(pos, idx)
            if low == 15:
                v = 255
                while v == 255:
                    v, pos, idx = byte(pos, idx)
        offset = pos
        index += 1
    return bytes(out)


def wrap(plain, original):
    r = EndianBinaryReader(plain)
    r.read_string_to_null(); r.read_u_int(); r.read_string_to_null(); r.read_string_to_null()
    headerpos = r.Position
    size = r.read_long(); cs = r.read_u_int(); us = r.read_u_int(); fl = r.read_u_int(); headend = r.Position
    r.align_stream(16); start = r.Position
    ci = plain[size - cs:size] if fl & 128 else plain[start:start + cs]
    info = bytearray(CompressionHelper.decompress_lz4(ci, us))
    n = struct.unpack_from('>i', info, 16)[0]
    pos = start if fl & 128 else start + cs
    if fl & 512:
        pos = (pos + 15) // 16 * 16
    sourceReader = EndianBinaryReader(original)
    sourceReader.Position = headend
    dec = asm.ArchiveStorageDecryptor(sourceReader)
    encHeader = original[headend:sourceReader.Position]
    blocks = []
    for i in range(n):
        u, c, bf = struct.unpack_from('>IIH', info, 20 + 10 * i)
        data = plain[pos:pos + c]
        pos += c
        if bf & 63:
            encrypted = encrypt_lz4(data, i, dec)
            assert bytes(dec.decrypt_block(encrypted, i)) == data
            data = encrypted
            struct.pack_into('>H', info, 28 + 10 * i, bf | 256)
        blocks.append(data)
    ci = CompressionHelper.compress_lz4(info)
    header = bytearray(plain[:headend])
    newflags = 0x643
    struct.pack_into('>III', header, headerpos + 8, len(ci), len(info), newflags)
    output = header + encHeader
    output.extend(bytes((-len(output)) % 16))
    output.extend(ci)
    output.extend(bytes((-len(output)) % 16))
    output.extend(b''.join(blocks))
    struct.pack_into('>Q', output, headerpos, len(output))
    return bytes(output), n
