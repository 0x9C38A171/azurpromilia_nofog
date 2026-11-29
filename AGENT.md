# AGENT.md — 匿名化强制规范（本仓库必守）

本仓库 `azurpromilia_nofog` 的所有改动、提交、发布**必须遵守以下匿名化规范**。逐条强制；违反即视为错误，需回退重做。

## A. 身份与提交署名
1. 提交的 **author 与 committer 必须是**：`0x9C38A171 <0x9C38A171@users.noreply.github.com>`。在**本仓库内**设置（`git config user.name/user.email`），**不得**使用全局真实身份。
2. 禁止在任何提交信息、代码、注释、文档中出现**真实姓名、个人邮箱、个人 GitHub 用户名/组织成员名**。
3. 禁止添加 `Co-Authored-By:`、模型/机器人署名、"Generated with …" 等任何署名尾注。
4. 禁止使用会写入真实或 bot 身份的全局 git 身份工具/插件/skill；只用第 1 条的匿名身份。
5. 提交信息用中性措辞；不含个人信息、设备信息、密钥线索。

## B. 严禁入库的敏感信息
6. 禁止提交任何密钥材料：游戏资源加密密钥及其文件（如 `key.hex`、任何 32 位 hex 密钥）、私钥（`*.pem`）、任何对称/非对称密钥。
7. 禁止提交任何访问令牌/凭据：`gho_*`、`ghp_*`、`github_pat_*`、OAuth token、`.netrc`、`.git-credentials`、SSH 私钥。
8. 禁止提交个人/设备标识：游戏账号 UID、设备型号/序列号、adb 序列号、手机号、聊天记录、含账号信息的截图。
9. 如需“内置”敏感数据到发布产物，只能放进 **Release 附件/安装包**，**绝不进入 git 仓库**，且不在文档/Release 说明中提及。

## C. 路径与个人信息
10. 代码/脚本/文档中禁止出现**本地个人路径**（如 `C:\Users\<用户名>\…`、`/home/<用户名>/…`）；一律用相对路径或占位符（`$PSScriptRoot`、`Get-Location`、`./`）。
11. 示例、日志、注释不得残留用户名、主机名、桌面路径或个人目录名。
12. 提交前必须全量扫描并清除上述信息，方可 `git add`。

## D. 发布（Release / PR / Issue / 评论）身份
13. 任何**公开写操作**（创建 Release、上传附件、PR、评论、打 tag）**必须使用机器人身份**（本组织 GitHub App 的 installation token → 显示为 `<app>[bot]`）或匿名账号 `0x9C38A171` 自身凭据。
14. **严禁用个人账号的 PAT/凭据**做公开写操作——否则页面会显示“<个人名> released this / commented”，泄露身份。
15. Release/评论作者必须是机器人或 `0x9C38A171`；发布后必须核对作者显示正确。
16. Git 推送可用任意有权限凭据，但**提交 author 必须是 A 节匿名身份**（推送者不公开显示，但作者会显示）。

## E. 文档与话术
17. 文档/Release 说明**不得提及密钥的来源、获取方式，或“需自备密钥”之类内容**；相关话题不写、不解释。
18. 不描述可关联到个人的调试过程、设备细节、账号信息。
19. 引用第三方代码时保留其原始 LICENSE 与出处，不掺入个人信息。

## F. 仓库卫生
20. `.gitignore` 必须至少排除：`debug/`、`toolchain/`、`*.nfp`、`dist/`、`*.zip`、`key.hex`、`**/key.hex`、`*.pem`、`*.log`、`__pycache__/`、凭据文件。
21. 不在仓库提交大体积二进制/派生资源（游戏资源补丁包等）；如需分发，走 Release 附件。
22. 每次只提交源码与必要脚本，保持仓库精简、可审计。

## G. 提交前强制自查（全部通过才可推送）
23. **身份检查**：`git log -1 --pretty='%an <%ae> | %cn <%ce>'` → 必须是 `0x9C38A171 <0x9C38A171@users.noreply.github.com>`。
24. **敏感扫描**（示例，应无命中；本文件自身示例串除外）：
    - `git grep -nE 'gho_|ghp_|github_pat_|BEGIN [A-Z ]*PRIVATE KEY|\.netrc|\.git-credentials' -- ':!AGENT.md'`
    - `git grep -nE 'C:.Users.|/home/[A-Za-z0-9_]+/' -- ':!AGENT.md'`
    - `git grep -nE '真实的个人用户名/邮箱/设备号' -- ':!AGENT.md'`
25. **文件审查**：`git status` / `git ls-files` 确认没有大文件、密钥、日志、截图、`debug/`、`toolchain/`。
26. **远端复核**：push 后核对提交作者、Release 作者显示为匿名/机器人。

## H. 违规处置
27. 发现泄露（误提交密钥/个人信息，或以个人身份发布）时：立即从提交历史与发布中移除、**轮换已泄露的凭据**，并按本规范重做。

28. 构建期密钥只能来自 .env（已 gitignore），经 `-D` 注入编译；禁止把密钥写进源码/仓库/生成文件（生成的 key 文件必须 gitignore）。
