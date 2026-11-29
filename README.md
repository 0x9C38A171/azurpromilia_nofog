# azurpromilia_nofog

蓝色星原（国服，包名 `com.manjuu.promilia`）**反人物虚化（NoFog）**资源补丁 —— KernelSU/Magisk 模块 + 预计算补丁包（`.nfp`）方案。

> 仅供学习 / 研究 UnityFS(UnityCN 蛮啾变体) 资源结构与本地补丁技术使用。

## 原理

角色资源包里有一个挂在 **`SkillCamera`**（技能相机）上的相机/虚化控制 `MonoBehaviour`，其中一组参数控制“镜头压到底/靠近时把角色淡出（虚化）”。把这些触发参数关掉即可关闭虚化：

| 参数 | 原值(示例) | 改为 |
|---|---|---|
| void_distance / hide_distance / void_npc_distance | 0.85 / 0.30 / 2.0 | 0 |
| void_npc_radius / voidNpcRadius | 3.5 / 4.0 | 0 |
| void_coefficient | 2 | 0 |
| void_start_angle / void_npc_angle / void_start_angle_mount | -48 / -50 / -58 | -360 |
| void_max_angle / void_max_angle_mount | -58 / -70 | 保留(不改) |
| hidenFx（若有） | [引用...] | 清空 [] |

改完保持**文件大小不变**并把**整包 CRC32 配平为原值**，使启动器自检通过。

## 两种落地（已内置）
- **缓存快速路径**：把每个目标包的“改动段最终字节”预计算成 `.nfp` 补丁包；设备端 `applypack` 只做 `seek+write`（零解密、零重压、内存 ~10MB、每包 0.07s）。带版本闸：`.nfp` 头含原包 `size+CRC`，版本不符自动跳过。
- **版本无关兜底**：`autopatch` 在设备上扫描并就地打补丁（块级流式、内存安全），用于游戏资源版本变化时自动重打。

## 目录
```
src/        纯 Mojo 核心（applypack / autopatch）、runner、lz4hc
module/     KernelSU 模块（apply.sh / customize.sh / uninstall.sh / bin / packs/）
tools/      packtool.py（生成 .nfp）、patch_v2.py（按 V2 规则打补丁）、build_packs.ps1
reference/  第三方参考实现（UnityPy 处理 UnityFS/UnityCN、CRC 配平）
docs/       参数与字段说明
```

## 构建（aarch64 静态）
见 `src/` 与 `module/bin/nofog`。核心用 Mojo 交叉编译为 aarch64 静态 ELF（`build.ps1` 使用 `wslc` + `glcr.b-data.ch/mojo/base:1.2.0` 与 `aarch64-linux-musl-gcc`）。

## 使用
1. 自行获取本版本 **UnityCN 密钥**，写入 `/data/adb/nofog/key.hex`（32 位 hex）。
2. 生成补丁包：用 `tools/patch_v2.py`（基于 `reference/`）把每个目标包打成已改版，再用 `tools/packtool.py` 生成 `.nfp` 放入 `module/packs/`；`module/packs/VERSION` 写当前游戏资源版本号。
3. 安装模块（KernelSU/Magisk 刷入）或 `sh module/apply.sh` 应用。
4. 卸载模块或用 `/data/adb/nofog/backup/` 中的原版备份还原。

## 已知限制
- “等长 + CRC 不变”约束下，需要改动足够多以便压缩塞回原槽；过大改动可能个别段塞不回（会跳过）。
- 预计算 `.nfp` 绑定资源版本；版本变化时用 `autopatch` 兜底或重新生成。
- 天空/星云中偶尔的亮线属**游戏原生**视觉，与本补丁无关。

## 参考 / 致谢
`reference/` 来自社区参考实现（UnityPy + lz4 + pycryptodome），见其 `LICENSE`。

## License
MIT（见 `LICENSE`）。`reference/` 按其自带许可。
