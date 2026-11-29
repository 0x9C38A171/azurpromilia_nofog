# packs/ —— 预计算补丁包目录

本目录存放 PC 侧预计算出的 `*.nfp` 补丁包（NFP1 格式）。设备端 `nofog` 二进制
只做 `seek+write`，不进行任何解密/重压。

命名约定：`<目标资源包文件名>.nfp`，例如目标包
`.../BundleFiles/qfmymfztscn20eq53nsyg.r` 对应 `packs/qfmymfztscn20eq53nsyg.r.nfp`。

生成方法（PC 上，需 UnityPy + lz4 + 密钥）：

```
# 1) 用 fork 的 nofog.py 或 patch_py.py 得到“已改包”
python nofog.py <原包.r> <输出目录>
# 2) 用 packtool.py 对比原包/已改包，产出 .nfp
python packtool.py <原包.r> <已改包.r> packs/<名>.nfp
```

`.nfp` 记录均为 `off/size` 定位的等长字节块，段内 CRC32 已配平，因此整包大小与
CRC32 与原包完全一致。
