# Claude Desktop 会话恢复工具（Windows）

> **用途：** 当旧 Claude 账号无法登录、被停用，或 Claude Desktop 更新/换号后，`Code → Recents` 变空，但本机 `.claude\projects` 中的 Claude Code 会话仍然存在时，把这些本地会话重新登记到当前账号的 Claude Desktop 侧栏。
>
> **状态：** 非官方恢复方案。它只重建本机 Desktop 的会话索引，不绕过账号限制，不恢复云端 Chat/Cowork 数据，也不会上传任何对话。

[English guide](README_EN.md)

---

## 这次真实恢复经历

一次实际案例中：

1. 旧 Claude Max 账号被停用，新建了 Claude Pro 账号。
2. 项目源码仍在原来的磁盘目录中。
3. `C:\Users\<用户名>\.claude\projects\` 下仍有大量 `.jsonl` 会话文件。
4. CLI 可以通过 `claude --resume <session-id>` 打开旧会话。
5. 新账号的 Claude Desktop `Code → Recents` 却一直为空。
6. 创建一个新账号的测试会话后，发现 Desktop 会在当前账号目录中生成 `local_*.json` 索引。
7. 为旧 `.jsonl` 会话生成对应的 `local_*.json`，并填写正确的 `cliSessionId`、`cwd`、标题和时间后，全部旧会话重新出现在 Desktop 侧栏。

最终恢复了多个项目的全部主会话和上下文。

---

## 原理：项目文件、对话正文和 Desktop 侧栏是三层数据

```text
项目源码和实验数据
F:\projects\my-project\
        │
        ├── 独立存在，不依赖 Claude 账号
        │
Claude Code 对话正文
%USERPROFILE%\.claude\projects\<项目编码目录>\<session-id>.jsonl
        │
        ├── 保存完整消息、工具调用、摘要和 Session ID
        │
Claude Desktop 侧栏索引
...\Claude\claude-code-sessions\<account-id>\<profile-id>\local_<id>.json
        │
        └── 通过 cliSessionId 指向上面的 JSONL
```

Claude Code 官方文档说明，CLI 会话会持续保存为本地 transcript，并且按项目目录管理；Desktop、CLI、Web 和 VS Code 各自维护自己的会话历史。因此，换账号后 Desktop 侧栏为空，并不等于本地 transcript 已被删除。

本工具做的事情只是：

```text
扫描仍存在的 UUID.jsonl
        ↓
读取 sessionId、cwd、时间、标题/首条消息
        ↓
使用当前账号创建的 Desktop 会话作为格式模板
        ↓
生成当前账号可读取的 local_<session-id>.json
        ↓
Claude Desktop 重新显示旧会话
```

---

## 适用场景

- 旧 Claude 账号无法登录或被停用，但仍在使用同一台电脑和同一个 Windows 用户。
- 更换 Claude Pro / Max / Team 账号后，Desktop 的 Code 会话列表为空。
- Claude Desktop 更新、重装或索引损坏后，`.jsonl` 仍在磁盘。
- CLI 中 `claude --resume` 可以找到旧会话，但 Desktop 看不到。
- Windows Store/MSIX 版产生了 `.json.tmp`，侧栏始终不显示。

## 不适用场景

- `.claude\projects` 已被删除，且没有备份。
- 只想恢复 Claude 网页普通 Chat、Projects 或 Cowork 云端记录。
- 换了电脑，但没有把旧电脑的 `.claude` 目录和项目文件复制过来。
- 想恢复 Git 未提交但已经从磁盘删除的代码；本工具不是文件恢复软件。
- macOS/Linux。当前脚本仅针对 Windows Desktop 索引路径。

---

## 安全说明

脚本默认只做 **Preview（预览）**，不会写入文件。真正恢复时使用 `-Apply`。

恢复模式下，脚本会：

- 要求 Claude Desktop 已完全退出。
- 自动备份当前账号的 Desktop 索引目录。
- 只读取 `.claude\projects` 中直接位于项目目录下、文件名为标准 UUID 的主会话。
- 自动排除 `subagents\workflows\agent-*.jsonl`、`journal.jsonl` 等内部日志。
- 不修改任何原始 `.jsonl`。
- 不修改项目源码。
- 不访问网络，不上传数据。
- 使用确定性的 `local_<cli-session-id>.json` 文件名，重复运行会更新同一索引，不会无限制造重复项。

> 在执行任何恢复前，仍建议手动备份 `%USERPROFILE%\.claude` 和项目目录。

---

## 环境要求

- Windows 10 或 Windows 11。
- **Windows PowerShell 5.1**（仓库中的 `.cmd` 会自动调用 `powershell.exe`）。
- Claude Desktop 已安装。
- 当前新账号能够在 Desktop 的 `Code` 页面创建一个本地会话。
- 旧会话位于：

```text
%USERPROFILE%\.claude\projects
```

---

## 快速使用

### 第 1 步：确认旧 transcript 还在

打开 PowerShell：

```powershell
Get-ChildItem "$env:USERPROFILE\.claude\projects" -Directory |
ForEach-Object {
    Get-ChildItem $_.FullName -File -Filter "*.jsonl" -ErrorAction SilentlyContinue
} |
Where-Object {
    $_.Name -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\.jsonl$'
} |
Measure-Object
```

只要数量不是 0，就有继续恢复的基础。

### 第 2 步：让当前账号生成一个 Desktop 模板

1. 使用当前要恢复到的账号登录 Claude Desktop。
2. 打开 `Code → New session`。
3. 选择任意临时目录，例如：

```text
C:\Users\<用户名>\Desktop\ClaudeRecoveryTemplate
```

4. 发送一句容易识别的消息，例如：

```text
RECOVERY-TEMPLATE，请只回复 OK。
```

5. 等待回复。
6. 从右下角托盘 **完全退出 Claude Desktop**，不要只关窗口。

这个新会话用于确定当前账号的 `<account-id>\<profile-id>` 目录和当前版本的索引格式。

### 第 3 步：先预览

双击：

```text
运行预览.cmd
```

或者执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\restore-claude-desktop-sessions.ps1
```

脚本会：

- 列出最近的 Desktop 索引模板，让你选择刚创建的测试会话。
- 扫描全部主会话。
- 在桌面输出 CSV 预览报告。
- 不写入 Desktop 索引。

### 第 4 步：执行恢复

完全退出 Claude Desktop 后，双击：

```text
运行恢复.cmd
```

或者执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\restore-claude-desktop-sessions.ps1 `
  -Apply
```

确认时输入：

```text
RESTORE
```

### 第 5 步：重新打开 Desktop

进入：

```text
Code → Show all sessions
```

建议设置：

```text
Group by → Project
Sort by  → Recency
```

---

## 只恢复特定项目

`-ProjectPathLike` 支持 PowerShell 通配符，可重复传入多个项目：

```powershell
.\restore-claude-desktop-sessions.ps1 `
  -ProjectPathLike "*实验四*", "*DKG*" `
  -Apply
```

恢复某个盘符下的全部项目：

```powershell
.\restore-claude-desktop-sessions.ps1 `
  -ProjectPathLike "F:\SCA-GPT\*" `
  -Apply
```

只预览最近 90 天的会话：

```powershell
.\restore-claude-desktop-sessions.ps1 `
  -ModifiedWithinDays 90
```

忽略小于 50 KB 的空会话或一次性会话：

```powershell
.\restore-claude-desktop-sessions.ps1 `
  -MinimumSizeKB 50 `
  -Apply
```

强制重建当前 profile 中已经存在的有效索引：

```powershell
.\restore-claude-desktop-sessions.ps1 `
  -ForceReindex `
  -Apply
```

通常不需要使用 `-ForceReindex`。

---

## CLI 兜底恢复

即使 Desktop 索引无法恢复，只要 JSONL 存在，仍可以在原项目目录中通过 Session ID 恢复：

```powershell
Set-Location "F:\projects\my-project"
claude --resume "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
```

也可以运行：

```powershell
claude --resume
```

然后：

- `↑ / ↓`：选择会话
- `Space`：预览
- `Enter`：恢复
- `Ctrl+A`：显示这台电脑上的全部项目

---

## 换账号时 CLI 仍显示旧 Max/Pro 计划

Desktop 和 CLI 的认证状态可能不同。进入 Claude Code 后检查：

```text
/status
```

需要切换时：

```text
/logout
/login
```

浏览器授权时确认登录的是新账号。换账号不会删除 `.claude\projects` 中的本地 transcript。

---

## Windows Store/MSIX 与 Win32 路径

脚本会自动检测以下两种常见路径。

### Windows Store / MSIX

```text
%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc\
LocalCache\Roaming\Claude\claude-code-sessions
```

### 独立 Win32 安装版

```text
%APPDATA%\Claude\claude-code-sessions
```

部分 MSIX 版本曾出现索引只能写成：

```text
local_<uuid>.json.tmp
```

却无法最终重命名为：

```text
local_<uuid>.json
```

Desktop 只枚举 `.json` 时，侧栏就会保持为空。本脚本读取 `.json` 和 `.json.tmp` 作为模板，但生成的恢复索引始终使用 `.json`。

若新会话持续只产生 `.json.tmp`，可以考虑改用 Anthropic 官网提供的独立 Windows 安装版。在卸载或迁移前务必备份数据。

---

## 标题恢复逻辑

脚本按以下顺序寻找标题：

1. 旧 Desktop 索引中的原始标题。
2. JSONL 中的 `customTitle`。
3. JSONL 中的 `aiTitle`。
4. Compaction 的 `summary`。
5. 第一条有效用户消息。
6. 项目目录名 + Session ID。

为避免多个会话同名，最终标题会附带日期和文件大小，例如：

```text
TVLA-agent · 2026-06-29 · 4.625MB
```

---

## 常见问题

### 1. `找不到 Claude Code transcript`

检查：

```text
%USERPROFILE%\.claude\projects
```

脚本只扫描直接位于各项目编码目录下的标准 UUID `.jsonl`。子代理日志不会被当作主会话。

### 2. `找不到有效的 Desktop 模板`

使用当前账号在 Desktop 新建一个 Code 会话，发送一句话，等待回复，然后完全退出 Desktop，再运行脚本。

### 3. 模板列表里同时出现旧账号和新账号

选择刚刚创建、修改时间最新、标题或 `cwd` 最容易识别的测试会话。脚本会显示目标账号/profile目录，并在写入前再次确认。

### 4. 脚本显示恢复成功，但 Desktop 还是空

依次检查：

1. `Status / Project / Environment / Last activity` 是否全部为 `All`。
2. 点击 `Show all sessions`。
3. 完全结束 Claude Desktop 进程后重新打开。
4. 检查目标目录是否存在 `local_*.json`。
5. 检查是否只有 `.json.tmp`。
6. 尝试独立 Win32 安装版。

### 5. `Unrecognized escape sequence`

这是某些旧脚本使用 PowerShell `ConvertTo-Json` 处理 Windows 路径时可能出现的写入/校验兼容问题。本项目使用 .NET `JavaScriptSerializer` 生成和校验 JSON，正确转义 `C:\`、`F:\` 等路径。

### 6. 会不会覆盖原对话？

不会。原对话位于 `.jsonl`，脚本只创建 Desktop 的小型索引 JSON。

### 7. 会不会恢复其他账号的云端内容？

不会。只能重新登记当前 Windows 用户磁盘上已经存在的本地 Claude Code transcript。

### 8. 可以删除测试模板会话吗？

全部恢复并确认正常后，可以在 Desktop 中删除或归档测试会话。不要在恢复前删除，因为它帮助脚本识别当前账号的索引目录和格式。

---

## 仓库文件

```text
.
├── README.md
├── README_EN.md
├── restore-claude-desktop-sessions.ps1
├── 运行预览.cmd
├── 运行恢复.cmd
├── LICENSE
└── .gitignore
```

---

## 风险与兼容性声明

Claude Desktop 的本地索引格式不是公开稳定 API，未来版本可能改变字段、目录或加载机制。本工具通过“复制当前版本自己生成的模板，再覆盖会话身份字段”来尽量降低兼容风险，但无法保证永久有效。

运行前请备份。建议先 Preview，再小范围恢复一个项目，确认正常后再恢复全部会话。

---

## 参考资料

- Claude Code 官方：Manage sessions  
  https://code.claude.com/docs/en/sessions
- Claude Code 官方：Authentication  
  https://code.claude.com/docs/en/authentication
- Claude Code 官方：Desktop application  
  https://code.claude.com/docs/en/desktop
- Anthropic Claude Code GitHub Issue：Desktop 缺失 `local_*.json` 索引时，磁盘上的 JSONL 不会显示  
  https://github.com/anthropics/claude-code/issues/58670
- Anthropic Claude Code GitHub Issue：Windows Store/MSIX 的 `.json.tmp` / EXDEV 问题  
  https://github.com/anthropics/claude-code/issues/48362
- Anthropic Claude Code GitHub Issue：索引被清空但 JSONL 可恢复  
  https://github.com/anthropics/claude-code/issues/51412
- Anthropic Claude Code GitHub Issue：Recents 为空，手工将 `.json.tmp` 改为 `.json` 后恢复  
  https://github.com/anthropics/claude-code/issues/58678

---

## License

MIT。详见 [LICENSE](LICENSE)。

本项目与 Anthropic 无隶属或官方合作关系。Claude、Claude Code 和 Claude Desktop 是其各自权利人的商标。
