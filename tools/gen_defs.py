# -*- coding: utf-8 -*-
"""构建前：从 .env 读取密钥，输出 16 个 -D M0..M15（掩码异或后的字节）给 mojo build。
用法: python tools/gen_defs.py    （仓库根执行；读 .env 的 AZUR_BUNDLE_KEY 或同名环境变量）
失败(未配置/非法)时退出码非 0。
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load_key():
    key = os.environ.get("AZUR_BUNDLE_KEY", "").strip()
    if not key:
        envp = os.path.join(ROOT, ".env")
        if os.path.exists(envp):
            for line in open(envp, encoding="utf-8"):
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                if k.strip() == "AZUR_BUNDLE_KEY":
                    key = v.strip().strip('"').strip("'")
                    break
    return key


def main():
    key = load_key()
    if len(key) != 32:
        sys.stderr.write("ERR: 需要 32 位 hex 的 AZUR_BUNDLE_KEY（.env 或环境变量）\n")
        sys.exit(1)
    try:
        kb = bytes.fromhex(key)
    except ValueError:
        sys.stderr.write("ERR: key 不是合法 hex\n")
        sys.exit(1)
    flags = []
    for i in range(16):
        masked = kb[i] ^ ((i * 0x1D + 0x5A) & 0xFF)
        flags.append("-D M%d=%d" % (i, masked))
    sys.stdout.write(" ".join(flags))


if __name__ == "__main__":
    main()
