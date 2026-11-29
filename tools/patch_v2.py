# -*- coding: utf-8 -*-
"""V2 规则补丁：关掉 SkillCamera 的 void 距离/角度触发淡出，保留 void_max_angle。
基于 reference/ 的流程（UnityPy -> save -> wrap -> repack 等长+CRC）。

用法:
  set AZUR_BUNDLE_KEY=<32位hex>
  python patch_v2.py <in.r> <outdir>
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(os.path.dirname(HERE), "reference")
sys.path.insert(0, REF)

import nofog  # noqa: E402  (reference/nofog.py)

# V2：不清 max_angle（置空 FLOAT_N361），其余照 reference 默认
nofog.FLOAT_N361 = set()
nofog.ALLKEYS = nofog.FLOAT0 | nofog.FLOAT_N360 | nofog.FLOAT_N361 | nofog.INT0 | {"hidenFx"}


def main():
    if len(sys.argv) < 3:
        print("usage: python patch_v2.py <in.r> <outdir>")
        return
    key = os.environ.get("AZUR_BUNDLE_KEY", "")
    nofog.setup(key)
    from pathlib import Path
    nofog.process_file(Path(sys.argv[1]), Path(sys.argv[2]))


if __name__ == "__main__":
    main()
