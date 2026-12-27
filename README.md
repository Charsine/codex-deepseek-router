# Codex DeepSeek Router v1.5

将常规任务自动分流给 DeepSeek Harness（DSH），由 GPT/Codex 负责规划、敏感内容、质量复核和故障接管。Windows 原生 PowerShell；macOS / Linux 原生 Shell，不额外要求 Python、Node.js、Git 或 GitHub CLI（但 DSH 自身的安装方式可能有自己的依赖）。

## 1. 手动安装 DeepSeek Harness

从 [DeepSeek Harness 官方页面](https://www.deepseek.com/harness/) 或 [官方仓库](https://github.com/deepseek-ai/deepseek-harness) 按对应系统说明手动安装。桌面版可通过 Manage dsh Command 将 CLI 加入 PATH；Linux 按官方提供的 CLI 安装方式操作。运行 `dsh --version` 确认。路由脚本不会安装、下载或修改 Harness。

## 2. 一键全流程安装 / 升级

直接在系统终端执行；无需事先下载脚本。以下远程命令仅适用于公开仓库，请确认来源由你控制。每次运行都是安装或升级，保留自定义词库与其他全局规则。

**Windows PowerShell 5.1 / 7：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Install.ps1').Content))
```

**macOS / Linux（Bash 或 Zsh）：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/install.sh)
```

自动完成：

1. 检查手动安装的 DSH CLI，不存在时提示，GPT 仍可处理任务。
2. 下载仓库中必要的规则、脚本、模块到临时目录。
3. 从上游下载并验证词库，生成本地复核词库。
4. 合并 Codex 全局 AGENTS.md，备份已有规则。
5. 配置每周日 03:00 本地时间自动更新任务（若系统不支持，降级为手动更新）。
6. 检查已有 DEEPSEEK_API_KEY 和本地凭据；通过 DeepSeek 官方 GET /models 接口进行认证验证（无推理请求，不提交提示词）。已验证的凭据直接复用；缺失或明确认证失败时，提示输入新的 API Key（输入隐藏）。若网络或服务异常，保留现有凭据，恢复后重新执行安装命令。
7. Windows 写入当前用户 DEEPSEEK_API_KEY 环境变量；Unix 将密钥保存在权限 0600 的用户凭据文件，规则调用 DSH 时在对应进程中导出 DEEPSEEK_API_KEY，无需修改 Shell 登录配置。安装进程不能修改父 Shell 的环境。

从 [DeepSeek API 平台](https://platform.deepseek.com/api_keys) 申请 Key。凭据保存在 `~/.config/deepseek-routing/api-key`（Windows 继承用户目录 ACL），不是加密密码库，不应同步或上传。

安装完成后重启 Codex，开启新会话。测试时可请求整理 TCP 握手流程，观察 DS 委派、DS 返回和 GPT 复核记录。若 DSH、API、网络或隐私筛查不可用，由 GPT 接管。

## 3. 一键更新关键词

**Windows PowerShell：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Update-Keywords.ps1').Content))
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/update-keywords.sh)
```

## 4. 一键配置关键词定期更新

全流程安装已经自动配置。此入口用于手动重建或补配定时任务。

**Windows PowerShell：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Schedule-Keywords.ps1').Content))
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/schedule-keywords.sh)
```

周日 03:00（本地时区）：Windows 使用任务计划程序（当前用户登录时），macOS 使用 LaunchAgent，Linux 使用用户 crontab。缺少调度器、后台服务或用户权限时手动运行第 3 节，不需要为路由器提升权限。

## 5. 一键卸载

**Windows PowerShell：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Uninstall.ps1').Content))
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/uninstall.sh)
```

卸载移除本工具管理的全局规则区块及定时任务，保留其他规则、备份、自定义词库和密钥，不卸载 DSH。重启 Codex 生效。密钥若另有使用，不应随路由器卸载而删除。

## 6. 下载到本机执行（备选）

在仓库中下载对应单个脚本或完整 ZIP。无需下载全部脚本；单独安装脚本将自动取得必要的模块，其余三个入口直接操作本机已安装路由器。Windows 在脚本所在目录执行 `& .\Install.ps1`；macOS/Linux 执行 `sh ./install.sh`。其他三个脚本同理：

| 用途 | Windows | macOS / Linux |
|---|---|---|
| 全流程安装或升级 | Install.ps1 | install.sh |
| 关键词更新 | Update-Keywords.ps1 | update-keywords.sh |
| 配置定期更新 | Schedule-Keywords.ps1 | schedule-keywords.sh |
| 卸载 | Uninstall.ps1 | uninstall.sh |

已有安装的本地脚本也在 `~/.codex/prompt-modules/deepseek`，设置 CODEX_HOME 时使用对应目录。可离线运行已安装卸载入口；更新及首次安装仍需联网。Windows 执行策略阻止脚本时请按系统策略处理，不降低组织安全策略。

## 7. 管理词库与模块

词库位置：`~/.codex/prompt-modules/deepseek/Keywords`（若设置 CODEX_HOME，目录随之变化）。

- `upstream-review.txt`：安装或更新时从 [chinese-keywords](https://github.com/jasonqng/chinese-keywords) 的历史研究 CSV 生成，不随仓库分发；仅作为 REVIEW。更新失败保留旧词库；首次下载失败或本地词库不完整时禁止委派。
- `local-block-terms.txt`、`local-review-terms.txt`：可选个人词库，每行一词，# 开头为注释，兼容旧版 block-terms.txt 和 review-terms.txt。自动更新不会覆盖。
- 本地扫描器只返回 CLEAR / REVIEW / BLOCK / ERROR 状态，不调用模型或上传词库。语义不确定时由 GPT 接管；词库不能保证全覆盖，也不是 DeepSeek 官方审核词表。

独立规则模块在 `Modules` 中。重新运行全流程脚本可升级并重建仓库版本；若自己编辑了已安装模块，则可通过内部管理器的 Build 操作重建。内部工具位于仓库 `internal`，不是面向用户的安装入口。非空 AGENTS.override.md 或超出保守 24 KiB 字节预算时停止合并，不覆盖其他规则。

## 8. 故障与最小环境

- 网络错误首次失败后最多额外重连三次；普通质量问题一次修正；明确拒答或敏感内容立即 GPT 接管。
- macOS/Linux 依赖系统 curl、tar、awk、grep、sort、iconv 等基础命令；调度器缺失则手动更新。精简发行版缺少基础命令时停止相关功能并由 GPT 接管。
- Shell 示例需要 Bash 或 Zsh 支持进程替换。没有 Bash 时可先下载脚本再用 POSIX sh 执行。
- 本工具是提示规则及本地预检，不是强制网络代理或防火墙。不会保证所有任务都被分流，也无法保证敏感内容绝对不被发送。
- 运行远程脚本前可以查看仓库源码；直接执行 main 分支意味着信任仓库当前版本。
