# 蓝色星原国际服反虚化 ｜ 作者：taisiringo

《蓝色星原：旅谣》**国际服（台服 / 日服）**的**反虚化**工具，去掉宿舍/家园、技能演出、战斗 3D 界面等处的虚化。

---

## ⚠️ 严禁倒卖 · 本项目完全免费

> **本工具从未授权任何人收费出售。**
>
> **如果你是花钱买到这个反虚化的，说明你被骗了。** 请立刻停止交易并举报卖家。
>
> 需要最新版本，请到官方 QQ 群免费获取。
>
> 转载、二次分发请保留本说明与作者信息，不得删除本声明。

---

## 📢 更新渠道变更（重要）

**以后所有版本更新只在 QQ 群发布，GitHub 不再更新文件。**

本仓库只保留历史版本、说明和源码，不再上传新的资源包。

**官方 QQ 群：`1055713417`**

群里有最新包、问题反馈和使用答疑。别在 GitHub 等更新了。

---

## 下载

> GitHub 上的资源包停在历史版本，之后的新版本只发在 QQ 群。

历史版本：见 [Releases](https://github.com/taisiringo/AzurPromilia-NoFog/releases)

**仓库源码不包含游戏替换资源，直接下载仓库 ZIP 无法完成反虚化。**

## ⚠️ 动手前必读

1. **先备份**要替换的原文件（复制到别处存着）。本包不附带还原文件，你自己备份的那份就是退路。
2. **完全退出游戏和启动器**，包括托盘里的后台程序，否则文件被占用会替换失败。
3. **千万别点启动器的「修复 / 校验文件」**——一点就会把改过的包还原成官方原版，反虚化直接没了。

## 操作方法（手动替换）

### 台服

1. 退出游戏和启动器。
2. 备份要替换的 4 个原文件。
3. 打开本包 `台服/` 文件夹，按 `复制目录.txt` 的说明，把 4 个文件复制到台服游戏目录（`AzurPromilia_Data`）的对应位置。
4. 启动游戏。

要替换的 4 个文件（相对 `AzurPromilia_Data`）：

```text
.res\default_package\BundleFiles\d3svzxgozq953wetzjanua.r
StreamingAssets\.res\default_package\s6ppge3l6q1q9htrof7qcq.r
StreamingAssets\.res\default_package\tsn5bfvm7hx6csi1reyrya.r
StreamingAssets\.res\default_package\wf4ksai7xalfafyxycu1g.r
```

### 日服

1. 退出游戏和启动器。
2. 打开游戏根目录（里面有 `AzurPromiliaJP_Data` 文件夹的那一层）。
3. **先把下面 4 个原文件备份到别处。**
4. 打开本包 `日服/安装/` 文件夹，把里面 4 个文件覆盖到游戏目录的对应位置。
5. 启动游戏。

要替换的 4 个文件：

```text
AzurPromiliaJP_Data\StreamingAssets\.res\default_package\6ffhq8vxxcxhajv2smenba.r
AzurPromiliaJP_Data\StreamingAssets\.res\default_package\f4izs5z5g3dowxewfbsww.r
AzurPromiliaJP_Data\StreamingAssets\.res\default_package\vrvljtvqpritdz11tc6eg.r
AzurPromiliaJP_Data\.res\default_package\BundleFiles\vcnqp22wy61m2n1z1kyxrg.r
```

游戏目录因人而异，常见位置如 `E:\YostarGames\AZUPRO_JP`、`D:\蓝色星原\YostarGames\AZUPRO_JP`，以你实际安装位置为准。

## 安装前确认版本（很重要）

### 日服

打开 `AzurPromiliaJP_Data\.res\default_package\ManifestFiles\`，看里面 `0release_default_package_数字.bytes` 的数字，**必须是 `3219598`**。

### 台服

打开 `AzurPromilia_Data\.res\default_package\ManifestFiles\`，看里面 `0release_default_package_数字.bytes` 的数字，**必须是 `3221746`**。

不是对应数字说明游戏已更新，本包不适用。硬装会导致启动器判定文件损坏、要求修复，可能要重下几十 GB。请等对应版本的新包（群里有）。

## 支持版本

| 项目 | 对应版本 |
| --- | --- |
| 日服游戏 | 资源版本 `3219598`，内置资源版本 `3075915`（游戏 1.0.2） |
| 台服游戏 | 资源版本 `3221746` |

## 反虚化范围

- 宿舍 / 家园场景中的人物虚化
- 技能演出镜头中的虚化
- 战斗 3D 界面中的虚化

原理是修改资源包内 MonoBehaviour 的虚化参数（`void_distance`、`hide_distance`、`void_coefficient`、`void_max_angle` 等），归零或设为 -360 使其失效。

## 资源校验

修改采用**等长替换及 CRC 配平**方案，保留原版资源大小、分段 CRC 和整包 CRC，使游戏自检通过。

## 还原

用你自己备份的原文件覆盖回游戏目录同名位置。

## 源码目录

```text
├─ nofog.py             # 主脚本：找虚化字段 → 改 → 重打包 → CRC 配平
├─ reencrypt_bundle.py  # 重新压缩加密（保留原包加密信封）
├─ crcpatch.py          # CRC32 线性配平
├─ 使用说明.txt          # 手动替换步骤 + 防骗声明
├─ requirements.txt     # 依赖
├─ CHANGELOG.md         # 更新记录
└─ README.md            # 项目说明
```

`crcpatch.py` 的 CRC 配平思路参考自 [xiayuan0817 / Azur-Promilia-Chinese-Translation-Script](https://github.com/xiayuan0817/Azur-Promilia-Chinese-Translation-Script)（Apache-2.0）。

### 开发者说明

- `.r` 为 YooAsset 打包的 UnityFS 包，内部是多个 AssetBundle 段紧邻拼接。
- 每段处理后需保证 `size` 不变、`CRC32` 等于原值；各段都配平后整包 `size` 与 `CRC32` 随之一致。
- 超槽位（压缩后仍大于原段）的段会跳过并在输出中提示。

## 问题反馈

**优先加 QQ 群 `1055713417`**（更新只在群里发）。

Issues 仍可提交，但不保证及时处理。

## 许可说明

项目源码许可见 [LICENSE](LICENSE)。游戏及第三方资源归原权利人所有，源码许可不代表对游戏资源的授权。

**本工具免费，严禁倒卖。**
