# 天才的陨落与天才回归

> **Claude Code 账号失效后的本地会话、项目上下文与 Desktop 记录恢复指南**
>
> 账号可能失效，订阅可能终止，但只要本地的 `.jsonl` 记忆仍然存在，项目上下文就有机会完整归来。

<p align="center">
  <strong>Genius Returns — Claude Code Session Recovery</strong>
</p>

<p align="center">
  Windows · Claude Code · Claude Desktop · Local Session Recovery
</p>

---

## 项目信息

建议在 GitHub 中这样设置：

| 项目 | 建议内容 |
|---|---|
| **Repository name（英文仓库名）** | `genius-returns-claude-recovery` |
| **README 中文标题** | `天才的陨落与天才回归` |
| **GitHub Description** | `Claude Code 账号失效后的本地会话、项目上下文与 Desktop 记录恢复工具` |
| **Topics** | `claude-code`, `claude-desktop`, `session-recovery`, `windows`, `powershell`, `jsonl` |

仓库名决定 GitHub 地址：

```text
https://github.com/<你的用户名>/genius-returns-claude-recovery
```

中文标题写在 `README.md` 第一行：

```markdown
# 天才的陨落与天才回归
```

两者互不冲突：仓库地址保持英文，进入仓库后首先看到中文标题。

---

## 这是什么

这是一个用于恢复 **Claude Code 本地会话** 的非官方 Windows 工具。

当你遇到下面的情况：

- 原 Claude 账号被停用、封禁或无法登录；
- 更换了新的 Claude Pro、Max 或 Team 账号；
- 项目源码仍然保存在电脑上；
- `%USERPROFILE%\.claude\projects` 中仍有大量 `.jsonl`；
- CLI 可以通过 `claude --resume` 打开旧会话；
- 但新账号的 Claude Desktop `Code → Recents` 一片空白；

本工具会扫描仍在磁盘上的 Claude Code transcript，并在当前账号的 Claude Desktop 索引目录中重建对应的会话入口。

它不会绕过账号限制，也不会访问旧账号云端。它恢复的是：

```text
本机已经存在、但 Desktop 侧栏暂时看不到的 Claude Code 会话。
```

---

## 一次真实恢复经历

这套方法来源于一次完整的实际恢复：

1. 原 Claude Max 账号被停用。
2. 新账号只有 Claude Pro。
3. 项目代码和实验数据仍保存在原目录。
4. `C:\Users\<用户名>\.claude\projects\` 中仍有大量旧会话 `.jsonl`。
5. 使用 CLI 可以恢复旧 Session。
6. `/desktop` 虽然提示转移成功，但新账号 Desktop 侧栏仍然为空。
7. 排查后发现：
   - 旧账号和新账号使用不同的 Desktop account/profile 索引目录；
   - 完整对话正文仍在 `.jsonl`；
   - Desktop 侧栏依赖另一层 `local_*.json`；
   - 索引中的 `cliSessionId` 负责关联真正的 transcript。
8. 使用新账号创建一个测试会话，取得当前版本的索引模板。
9. 根据旧 `.jsonl` 自动生成新账号可读取的索引。
10. 多个项目、全部主会话和完整项目上下文重新出现在 Claude Desktop 中。

---

## 恢复原理

Claude Code 的本地数据可以理解为三层。

### 1. 项目源码和实验数据

```text
F:\projects\my-project\
```

它们与 Claude 账号相互独立。只要没有删除，换账号不会让代码消失。

### 2. Claude Code 会话正文

```text
%USERPROFILE%\.claude\projects\<项目编码目录>\<session-id>.jsonl
```

这些 `.jsonl` 通常保存：

- 用户与 Claude 的消息；
- 工具调用；
- 文件操作记录；
- Compaction 摘要；
- Session ID；
- 原项目目录 `cwd`；
- Git 分支等上下文。

### 3. Claude Desktop 侧栏索引

Windows Store / MSIX 常见位置：

```text
%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc\
LocalCache\Roaming\Claude\claude-code-sessions\
<account-id>\<profile-id>\local_<uuid>.json
```

独立 Win32 版常见位置：

```text
%APPDATA%\Claude\claude-code-sessions\
<account-id>\<profile-id>\local_<uuid>.json
```

索引文件很小，主要保存：

- `sessionId`
- `cliSessionId`
- `cwd`
- `title`
- `createdAt`
- `lastActivityAt`
- 当前 Desktop 版本需要的其他字段

其中：

```text
cliSessionId
```

用于指向 `.claude\projects` 中真正的会话 transcript。

因此：

```text
Desktop 侧栏为空
≠
JSONL 会话已经消失
```

本工具做的事情如下：

```text
扫描本地 UUID.jsonl
        ↓
提取 sessionId、cwd、标题、时间
        ↓
读取当前新账号创建的 Desktop 模板
        ↓
生成当前账号可读取的 local_<session-id>.json
        ↓
Claude Desktop 重新显示旧会话
```

---

## 适用场景

本工具适合：

- 旧 Claude 账号无法登录或被停用；
- 更换 Claude 账号后，Desktop 的 Code 会话列表为空；
- Claude Desktop 更新、重装或本地索引损坏；
- `claude --resume` 能打开旧会话，但 Desktop 看不到；
- Windows Store / MSIX 版本只留下 `.json.tmp`；
- 同一台电脑、同一个 Windows 用户下恢复旧会话；
- 已经从旧电脑复制回 `.claude` 和项目目录。

---

## 不适用场景

本工具不能：

- 恢复已经被删除且没有备份的 `.jsonl`；
- 恢复 Claude 网页普通 Chat 的云端聊天；
- 恢复 Claude 网页 Projects、Artifacts 或 Cowork 云端记录；
- 绕过账号封禁、订阅限制或服务端权限；
- 从旧账号服务器下载已不可访问的数据；
- 恢复已经从硬盘删除的源代码；
- 替代 Git、文件备份或磁盘数据恢复软件；
- 保证永久兼容未来所有 Claude Desktop 版本。

---

## 安全设计

脚本默认进入 **预览模式**，不会直接修改 Desktop 索引。

只有显式使用：

```powershell
-Apply
```

并输入：

```text
RESTORE
```

后才会写入。

恢复模式下，脚本会：

- 检查 Claude Desktop 是否已经完全退出；
- 自动备份目标 account/profile 索引目录；
- 只扫描标准 UUID 文件名的主会话；
- 自动排除子代理 workflow 日志；
- 不修改任何原始 `.jsonl`；
- 不修改项目源码；
- 不访问网络；
- 不上传对话；
- 写入后重新读取并验证 JSON；
- 使用确定性的索引文件名，重复运行不会无限制造重复项。

仍然建议在操作前手动备份：

```text
%USERPROFILE%\.claude
```

以及所有重要项目目录。

---

## 仓库结构

```text
genius-returns-claude-recovery/
├── README.md
├── README_EN.md
├── restore-claude-desktop-sessions.ps1
├── 运行预览.cmd
├── 运行恢复.cmd
├── LICENSE
└── .gitignore
```

---

## 环境要求

- Windows 10 或 Windows 11；
- Windows PowerShell 5.1 或 PowerShell 7；
- Claude Desktop 已安装；
- 当前账号可以在 Desktop 的 Code 页面创建本地 Session；
- 旧会话仍位于：

```text
%USERPROFILE%\.claude\projects
```

---

# 快速恢复

## 第 0 步：不要先卸载或清理数据

在确认恢复成功前，不要删除：

```text
%USERPROFILE%\.claude
%APPDATA%\Claude
%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc
```

也不要运行会清理 AppData 的软件。

---

## 第 1 步：完整备份

在 PowerShell 中执行：

```powershell
$backup = Join-Path $env:USERPROFILE (
    "Desktop\Claude-Recovery-Backup-" +
    (Get-Date -Format "yyyyMMdd-HHmmss")
)

New-Item -ItemType Directory -Path $backup -Force | Out-Null

Copy-Item "$env:USERPROFILE\.claude" `
    "$backup\.claude" `
    -Recurse `
    -Force

Write-Host "备份位置：$backup"
```

项目源码和数据也应单独备份。

---

## 第 2 步：确认旧 transcript 仍在

```powershell
Get-ChildItem "$env:USERPROFILE\.claude\projects" -Directory |
ForEach-Object {
    Get-ChildItem $_.FullName `
        -File `
        -Filter "*.jsonl" `
        -ErrorAction SilentlyContinue
} |
Where-Object {
    $_.Name -match (
        '^[0-9a-fA-F]{8}-' +
        '[0-9a-fA-F]{4}-' +
        '[0-9a-fA-F]{4}-' +
        '[0-9a-fA-F]{4}-' +
        '[0-9a-fA-F]{12}\.jsonl$'
    )
} |
Measure-Object
```

只要 `Count` 大于 0，就有继续恢复的基础。

也可以查看最近的会话：

```powershell
Get-ChildItem "$env:USERPROFILE\.claude\projects" `
    -Recurse `
    -File `
    -Filter "*.jsonl" |
Where-Object {
    $_.Name -match (
        '^[0-9a-fA-F]{8}-' +
        '[0-9a-fA-F]{4}-' +
        '[0-9a-fA-F]{4}-' +
        '[0-9a-fA-F]{4}-' +
        '[0-9a-fA-F]{12}\.jsonl$'
    )
} |
Sort-Object LastWriteTime -Descending |
Select-Object -First 20 `
    LastWriteTime,
    @{Name="MB"; Expression={
        [math]::Round($_.Length / 1MB, 3)
    }},
    FullName |
Format-Table -AutoSize
```

---

## 第 3 步：确认 CLI 可以恢复

进入原项目目录：

```powershell
Set-Location "F:\projects\my-project"
```

打开 Session 选择器：

```powershell
claude --resume
```

或者直接指定完整 Session ID：

```powershell
claude --resume "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
```

Session 选择器中通常可以使用：

- `↑ / ↓`：移动；
- `Space`：预览；
- `Enter`：恢复；
- `Ctrl+A`：查看全部项目。

这一步不是批量恢复的必要条件，但可以证明 transcript 本身仍然有效。

---

## 第 4 步：确认 CLI 登录的是新账号

Claude Desktop 和 CLI 的账号可能不同。

进入 Claude Code 后输入：

```text
/status
```

需要切换时：

```text
/logout
```

然后：

```text
/login
```

浏览器授权时确认选择的是准备恢复到的新账号。

重新登录不会删除 `.claude\projects` 中的 transcript。

---

## 第 5 步：用新账号创建一个模板 Session

1. 使用目标账号登录 Claude Desktop；
2. 打开：

```text
Code → New session
```

3. 选择一个临时目录，例如：

```text
C:\Users\<用户名>\Desktop\ClaudeRecoveryTemplate
```

4. 发送：

```text
RECOVERY-TEMPLATE，请只回复 OK。
```

5. 等待 Claude 正常回复；
6. 从 Windows 右下角托盘 **完全退出 Claude Desktop**。

不要只关闭主窗口。脚本写索引时 Desktop 必须完全退出，否则应用可能覆盖新文件。

---

## 第 6 步：下载并解压本仓库

克隆：

```powershell
git clone https://github.com/<你的用户名>/genius-returns-claude-recovery.git
cd genius-returns-claude-recovery
```

或者在 GitHub 页面选择：

```text
Code → Download ZIP
```

解压后进入目录。

---

## 第 7 步：先运行预览

双击：

```text
运行预览.cmd
```

或者：

```powershell
powershell -NoProfile `
    -ExecutionPolicy Bypass `
    -File .\restore-claude-desktop-sessions.ps1
```

脚本会：

1. 自动检测 Win32 和 MSIX 数据目录；
2. 列出最近的有效 Desktop 模板；
3. 让你选择刚创建的测试 Session；
4. 扫描全部主会话；
5. 自动排除子代理内部日志；
6. 在桌面生成预览 CSV；
7. 不写入 Desktop 索引。

仔细确认：

- 项目目录是否正确；
- Session 数量是否合理；
- 标题是否可识别；
- 是否混入不需要的项目。

---

## 第 8 步：执行恢复

完全退出 Claude Desktop 后，双击：

```text
运行恢复.cmd
```

或者：

```powershell
powershell -NoProfile `
    -ExecutionPolicy Bypass `
    -File .\restore-claude-desktop-sessions.ps1 `
    -Apply
```

脚本显示目标目录和会话数量后，输入：

```text
RESTORE
```

正常结果类似：

```text
Successfully written: 24
Failed:               0
```

同时会生成：

- Desktop 索引备份；
- 恢复成功清单；
- 失败清单；
- 预览清单。

---

## 第 9 步：重新打开 Claude Desktop

打开：

```text
Code → Show all sessions
```

建议设置：

```text
Group by → Project
Sort by  → Recency
```

过滤器建议暂时全部设为：

```text
Status        → All
Project       → All
Environment   → All
Last activity → All
```

恢复出的标题通常类似：

```text
TVLA-agent · 2026-06-29 · 4.625MB
```

日期和文件大小用于区分同项目中的多个 Session。

---

# 高级用法

## 只恢复特定项目

`-ProjectPathLike` 支持 PowerShell 通配符：

```powershell
.\restore-claude-desktop-sessions.ps1 `
    -ProjectPathLike "*实验四*", "*DKG*" `
    -Apply
```

恢复某个目录下的全部项目：

```powershell
.\restore-claude-desktop-sessions.ps1 `
    -ProjectPathLike "F:\SCA-GPT\*" `
    -Apply
```

---

## 只预览最近 90 天

```powershell
.\restore-claude-desktop-sessions.ps1 `
    -ModifiedWithinDays 90
```

---

## 忽略特别小的空会话

例如忽略小于 50 KB 的 transcript：

```powershell
.\restore-claude-desktop-sessions.ps1 `
    -MinimumSizeKB 50 `
    -Apply
```

注意：小文件不一定无用。首次恢复建议先预览，不要直接设太高。

---

## 手动指定模板索引

当脚本列出的候选很多时，可以直接指定新账号测试 Session 的索引文件：

```powershell
.\restore-claude-desktop-sessions.ps1 `
    -TemplateIndexFile (
        "C:\完整路径\local_xxxxxxxx.json"
    ) `
    -Apply
```

模板必须由当前目标账号和当前 Desktop 版本创建。

---

# 标题恢复规则

脚本按照以下顺序寻找标题：

1. 旧 Desktop 索引中的原标题；
2. JSONL 中的 `customTitle`；
3. JSONL 中的 `aiTitle`；
4. Compaction 的 `summary`；
5. 第一条有效用户消息；
6. 项目目录名和 Session ID。

为了避免同名，最后会附加：

```text
日期 + JSONL 大小
```

例如：

```text
Self-evolving · 2026-07-05 · 16.864MB
```

---

# 为什么不能只复制旧账号索引目录

直接复制旧账号的整个：

```text
<account-id>\<profile-id>
```

不一定有效，因为：

- 新旧账号的 account ID 不同；
- profile ID 可能不同；
- Desktop 版本可能改变索引 schema；
- 旧文件可能包含旧账号的 bridge 信息；
- MSIX 目录虚拟化可能改变实际存储位置；
- 某些文件可能已经损坏或停留在 `.json.tmp`。

更稳妥的做法是：

1. 让当前账号创建一个模板；
2. 复制当前版本认可的 schema；
3. 只替换会话身份、目录、标题和时间；
4. 清理不应复用的 bridge 字段；
5. 写入后重新验证。

这正是本脚本采用的方法。

---

# Windows Store / MSIX 问题

Microsoft Store 版常见安装位置：

```text
C:\Program Files\WindowsApps\
Claude_<版本>_x64__pzs8sxrjxfjjc
```

数据常被虚拟化到：

```text
%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc\
LocalCache\Roaming\Claude
```

有些版本可能留下：

```text
local_<uuid>.json.tmp
```

但没有最终生成：

```text
local_<uuid>.json
```

这会导致 transcript 存在，但 Desktop Recents 一直为空。

本脚本：

- 可以把 `.json.tmp` 作为模板候选；
- 生成的恢复索引始终写成 `.json`；
- 写入后会重新解析验证。

若当前账号连测试 Session 都只能生成 `.json.tmp`，可尝试：

1. 更新 Claude Desktop；
2. 完全退出后重新打开；
3. 更换临时目录到 `C:` 盘；
4. 改用 Anthropic 官网独立 Windows 安装版；
5. 迁移前备份 `.claude` 和 Desktop 索引目录。

---

# 常见问题

## 1. 找不到 `.claude\projects`

检查：

```powershell
Test-Path "$env:USERPROFILE\.claude\projects"
```

若结果是 `False`，可能是：

- 使用了另一个 Windows 用户；
- `.claude` 被清理；
- 数据在旧电脑；
- 曾经使用不同的 HOME 目录；
- 安装方式或环境改变了用户目录。

---

## 2. 扫描结果特别多

Claude Code 会产生大量子代理日志，例如：

```text
subagents\workflows\agent-*.jsonl
journal.jsonl
```

本脚本只读取直接位于项目编码目录下、文件名为标准 UUID 的主会话，因此不会把这些内部日志恢复为侧栏 Session。

---

## 3. 标题全是空的

旧版本 transcript 可能没有 `aiTitle` 或 `customTitle`。

脚本会退回到：

- summary；
- 第一条用户问题；
- 项目目录名；
- 日期；
- 文件大小。

---

## 4. `/desktop` 显示成功，但 Desktop 还是空

这通常说明：

- CLI 会话本身成功保存；
- 但当前账号的 Desktop 索引没有生成；
- 或索引写到了另一个 account/profile；
- 或 MSIX 只留下 `.json.tmp`；
- 或 Desktop 正在使用过滤器隐藏会话。

本工具正是为这种情况设计的。

---

## 5. `Unrecognized escape sequence`

这是 Windows 路径中的反斜杠被错误写入 JSON 时可能出现的错误。

例如：

```text
F:\projects\my-project
```

若没有正确转义，JSON 解析器会失败。

本项目使用 Windows 自带的 .NET `JavaScriptSerializer` 生成并校验 JSON，确保路径被正确写成合法 JSON。

---

## 6. 恢复会覆盖原对话吗

不会。

原对话保存在：

```text
*.jsonl
```

脚本只创建或更新小型：

```text
local_*.json
```

索引。

---

## 7. 能不能只恢复最后一个 Session

可以，但最后修改的 Session 不一定是最完整的主会话。

挑选时建议同时考虑：

- 最后活动时间；
- JSONL 大小；
- 用户回合数；
- 标题；
- 第一条用户消息；
- 是否带前序 Compaction 摘要。

批量恢复后再在 Desktop 中挑选，通常比提前猜测更安全。

---

## 8. 新 Session 能看到其他 Session 吗

默认不能直接读取其他 Session 的完整聊天正文。

它能看到：

- 同一项目目录下的代码；
- Git 状态和提交；
- `CLAUDE.md`；
- 项目文件中已经保存的结果；
-可能存在的项目级记忆。

若重要结论只存在旧 Session 对话中，仍应恢复对应 Session。

---

## 9. 换账号会删除本地 Session 吗

通常不会。

登录凭据、项目源码、JSONL transcript 和 Desktop 索引属于不同层次。退出旧账号、登录新账号本身不应删除 `.claude\projects`。

但卸载、系统清理、删除用户目录或手动删除 `.claude` 可能造成数据丢失。

---

## 10. 恢复成功后可以删除模板 Session 吗

可以。

确认所有旧 Session 都正常显示并能打开后，可以在 Desktop 中归档或删除测试模板 Session。

---

# 回滚

每次 Apply 都会备份目标 Desktop account/profile 目录。

要回滚：

1. 完全退出 Claude Desktop；
2. 找到本次输出目录中的：

```text
desktop-index-backup
```

3. 删除或移走当前目标 profile 目录；
4. 将备份内容复制回原位置；
5. 重新打开 Desktop。

原始 `.jsonl` 始终不需要回滚，因为脚本不会修改它们。

---

# 上传到 GitHub

## 新建仓库

在 GitHub 创建新仓库时填写：

```text
Repository name:
genius-returns-claude-recovery
```

Description：

```text
Claude Code 账号失效后的本地会话、项目上下文与 Desktop 记录恢复工具
```

建议选择：

```text
Public
```

不要让 GitHub 自动生成新的 README、`.gitignore` 或 License，因为本项目已经包含这些文件。

---

## 命令行上传

进入解压后的仓库目录：

```powershell
git init
git add .
git commit -m "Initial release: 天才的陨落与天才回归"
git branch -M main
git remote add origin `
    https://github.com/<你的用户名>/genius-returns-claude-recovery.git
git push -u origin main
```

---

## 已经创建了其他名字的仓库

在 GitHub 仓库中进入：

```text
Settings → General → Repository name
```

修改为：

```text
genius-returns-claude-recovery
```

本地仓库随后检查远程地址：

```powershell
git remote -v
```

必要时更新：

```powershell
git remote set-url origin `
    https://github.com/<你的用户名>/genius-returns-claude-recovery.git
```

---

# 隐私建议

公开仓库前检查：

- 脚本中是否写死了个人用户名；
- 是否包含真实 account ID 或 profile ID；
- 是否包含真实项目路径；
- 是否包含 Session ID；
- 是否上传了 `.jsonl`；
- 是否上传了恢复结果 CSV；
- 是否上传了备份索引；
- 是否包含邮箱、令牌或凭据。

本仓库提供的通用脚本不包含本次真实恢复中的个人 Session ID 和账号目录。

绝对不要公开上传：

```text
%USERPROFILE%\.claude
*.jsonl
.credentials.json
desktop-index-backup
恢复结果.csv
```

---

# 技术限制

Claude Desktop 的本地索引格式不是公开稳定 API。

未来版本可能修改：

- 存储目录；
- account/profile 层级；
- JSON 字段；
- session 加载逻辑；
- MSIX 虚拟化行为；
- transcript 格式。

本工具通过“读取当前版本自己生成的模板，再替换必要字段”降低兼容风险，但不能保证永久有效。

首次使用建议：

1. 先备份；
2. 先 Preview；
3. 先恢复一个项目；
4. 确认可以正常打开；
5. 再批量恢复。

---

# 参考资料

- Claude Code — Manage sessions  
  https://code.claude.com/docs/en/sessions

- Claude Code — Authentication  
  https://code.claude.com/docs/en/authentication

- Claude Code — Desktop application  
  https://code.claude.com/docs/en/desktop

- Anthropic Claude Code GitHub Issue：JSONL 存在但 Desktop 索引缺失  
  https://github.com/anthropics/claude-code/issues/58670

- Anthropic Claude Code GitHub Issue：Windows Store / MSIX `.json.tmp` 问题  
  https://github.com/anthropics/claude-code/issues/48362

- Anthropic Claude Code GitHub Issue：索引损坏后从 JSONL 重建  
  https://github.com/anthropics/claude-code/issues/51412

- Anthropic Claude Code GitHub Issue：将 `.json.tmp` 修复为 `.json`  
  https://github.com/anthropics/claude-code/issues/58678

---

# 免责声明

本项目不是 Anthropic 官方工具，与 Anthropic 没有隶属、合作或授权关系。

本工具仅用于恢复用户自己电脑上已经存在的本地 Claude Code transcript。使用者应确保自己有权访问和处理相关数据。

作者不保证：

- 所有 Claude Desktop 版本都兼容；
- 所有会话都能完整恢复；
- 索引格式未来不会改变；
- 脚本不会因环境差异产生意外结果。

请务必备份后再操作。

---

# License

MIT License，详见 [LICENSE](LICENSE)。

---

<p align="center">
  <strong>账号会消失，记忆不会。</strong>
</p>

<p align="center">
  当本地的 JSONL 仍然存在，天才便仍有归来的可能。
</p>
