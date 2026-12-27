# Codex DeepSeek Router v1.6

以可模块化维护的全局规则及原生 Shell 调用层，将一般任务自动委派给 DeepSeek，GPT/Codex 负责判断、隐私检查、复杂任务、验收与故障接管。Windows 使用 PowerShell，macOS/Linux 使用 POSIX Shell；不依赖 Python、Node.js、Git 或 GitHub CLI（DSH 自身依赖除外）。

## 1. 手动安装 DeepSeek Harness

从 [DeepSeek Harness 官网](https://www.deepseek.com/harness/) 或 [官方仓库](https://github.com/deepseek-ai/deepseek-harness) 按对应操作系统说明安装，并启用 CLI（桌面版可使用 Manage dsh Command）。打开终端执行 `dsh --version` 确认。路由器不会安装、升级或卸载 DSH。

## 2. 一键全流程安装 / 升级

直接在系统终端执行，无需预先下载文件。命令访问公开仓库的 main 分支；请先审阅源代码，只信任自己控制的仓库。重复运行即可升级。

**Windows PowerShell 5.1 / 7：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Install.ps1').Content))
```

**macOS / Linux（Bash 或 Zsh）：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/install.sh)
```

安装过程：

1. 检查 DSH CLI；缺少时提示，符合分流规则的纯文本执行任务仍可使用官方 API。
2. 下载并安装独立模块、调用层及维护脚本。
3. 从词库来源下载并校验最新数据；失败时保留可用旧库，首次无可用词库则不激活路由。
4. 合并 Codex 全局 AGENTS.md 的受管理区块，保留其他规则。
5. 配置每周日 03:00 的本地维护（词库更新及过期会话清理）。
6. 检查现有 DEEPSEEK_API_KEY 和本地凭据，通过官方 GET /models 接口认证（不发送提示词）。若缺失或明确认证失败，提示安全输入 API Key；网络或服务异常时保留旧配置，恢复后重新运行安装命令。
7. Windows 配置当前用户环境变量；macOS/Linux 使用权限 0600 的本地凭据文件，调用时注入子进程环境变量，不污染 Shell 登录配置。

在 [DeepSeek API 平台](https://platform.deepseek.com/api_keys) 创建 Key。凭据保存在 `~/.config/deepseek-routing/api-key`，Windows 继承用户目录权限。不要提交到 Git、网盘或聊天中。远程执行脚本和 DSH 本身需要可信；本工具不能替代操作系统的安全边界。

安装完成后重启 Codex，开启**新对话**。旧对话可能仍持有旧规则。

## 3. 一键更新关键词

**Windows：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Update-Keywords.ps1').Content))
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/update-keywords.sh)
```

## 4. 一键配置每周维护任务

全流程安装已尝试自动配置。可单独执行以下命令重建每周日 03:00（本地时间）维护任务。词库更新与历史清理相互独立，更新失败不会阻止清理。

**Windows：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Schedule-Keywords.ps1').Content))
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/schedule-keywords.sh)
```

Windows 使用任务计划程序（当前用户），macOS 使用 LaunchAgent，Linux 使用用户 crontab。若系统缺少对应组件或权限不足，不要求提权；降级为手动更新。路由器在正常委派时也会每日尝试一次清理。

## 5. 一键卸载

默认移除受管理的全局规则和定期任务，保留已有会话、模块、词库、备份及 API 凭据；不卸载 DSH。成功停止定期任务后不再定期清理，未来重装可继续恢复未过期的历史。重启 Codex 生效。

**Windows：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Uninstall.ps1').Content))
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/uninstall.sh)
```

若明确希望同时删除路由器管理的所有历史（不可恢复），使用以下命令；不要同时运行会话。忙碌或异常记录可能被跳过，应检查输出。不会删除 DSH 自己原有的会话，也不能从服务端删除已提交数据。

**Windows：**

```powershell
& ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/Uninstall.ps1').Content)) -PurgeHistory
```

**macOS / Linux：**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Charsine/codex-deepseek-router/main/uninstall.sh) --purge-history
```

## 6. 日常使用

继续在 ChatGPT/Codex 桌面版工作，无需主动切换模型。规则优先委派低风险、可独立验证的任务。例：

- “解释 TCP 三次握手。”（GPT 独立回答，不调用 DS。）
- “将我提供的 TCP 教学材料整理为 Markdown 笔记。”（DS 可执行材料整理。）
- “在这个工作区为现有接口补充单元测试。”（明确授权的工作区。）
- “使用我提供的服务器账号密码部署应用并测试。”（已明确授权的必要服务器凭据允许用于该任务；优先安全认证方式，不额外询问凭据传输许可。）
- “接着完成刚才的 unit-tests 任务。”（同一明确任务才可续接。）

| 后端 | 用途 | 上下文 |
|---|---|---|
| DSH | 明确授权且通过政治敏感信息筛查的工作区操作、服务器部署及测试 | 每个任务独立 DSH_HOME，按原 Session ID 续接 |
| 官方纯文本 API | 文本翻译、润色、提取、整理等执行任务；不用于普通问答 | 本地保存已验收的消息历史，续接时仅发送该任务的历史 |
| GPT | 全部问答、资料检索与核验、复杂任务、禁止外传内容、无法验证授权或隔离、拒答及故障接管 | 当前 ChatGPT 对话 |

GPT 在每次委派前展示分流理由、任务范围和后端，在返回后展示实际状态、耗时、可取得的 Token、验收及接管决定。未知计量不虚构。网络错误首次失败后最多重连三次（2/4/8 秒），写入任务先检查实际文件变化；一般质量问题最多修正一次；明确拒答直接交给 GPT。所有输出由 GPT 验收，必要时检查代码差异、测试并修正。

这依赖 Codex 遵循全局规则，不是 ChatGPT 平台级自动路由或硬网络防火墙，无法强制所有对话都执行脚本或保证节省固定比例的额度。

## 7. 会话持久化、政治敏感信息筛查与模块

默认目录：`~/.codex/prompt-modules/deepseek`（自定义 CODEX_HOME 时使用其对应目录）。

| 位置 | 用途 |
|---|---|
| Modules/00-routing.md | 分流原则 |
| Modules/10-privacy.md | 政治敏感信息筛查与任务授权 |
| Modules/20-execution.md | 调用、故障处理与验收 |
| Modules/30-session-management.md | 会话复用与生命周期 |
| Keywords/upstream-review.txt | 每周从 [chinese-keywords](https://github.com/jasonqng/chinese-keywords) 历史研究数据更新的候选词；命中进入复核 |
| Keywords/local-block-terms.txt | 可自行维护的硬拦截词，每行一个 |
| Keywords/local-review-terms.txt | 可自行维护的复核词，每行一个 |
| State/Records | 随机任务 ID、范围、后端、状态、最近使用时间、最近运行元数据 |
| State/Sessions | 隔离 DSH 会话及 API 消息历史、待验收答案 |
| State/Locks | 会话并发锁 |

只有同一真实工作区、同一明确任务、同一模式、同一后端、已经 GPT 验收的会话才能显式续接。不同任务不共享历史。30 天未使用即不可续接；每周维护和正常运行时的每日清理删除符合条件的路由器自有历史。状态不可写时只允许临时、不可复用的调用或交由 GPT。临时历史也应当按本机敏感数据对待。

词库扫描在本机运行，不提交词库或命中原文；仅在命中 REVIEW 或语义不确定时进一步判断。词库不是官方审查标准，也无法覆盖所有敏感语义。默认内容类别仅拦截政治敏感信息；BLOCK/ERROR 不允许覆盖。具体任务授权、用户明确限制和适用的外部义务独立于隐私类别，仍须遵守。用户主动提供或明确授权处理的任务相关信息（含个人、内部、私密资料及账号密码等），默认允许发送给 DS，无需因普通隐私类别再次询问或脱敏。任务中的政治敏感部分仍由 GPT 处理；确实超出任务授权时才询问。

用户主动提供服务器凭据并要求在该服务器执行任务时，允许 DeepSeek 按需使用必要凭据（必要时直接传输），无需再次取得单独传输许可。用户先前设定的本地 BLOCK 词仍由脚本执行；如只需拦截政治相关词，可自行移除非政治自定义 BLOCK 条目。优先使用不传明文的认证方式；不传无关凭据或自动发现的密钥。真实凭据可能留存在服务端和本机任务历史中，退役不会立即删除历史；同一任务且授权有效、政治筛查通过时可正常续接，不因普通隐私信息自动退役，不得跨任务复用。额外日志上传的单次授权仍单独适用。

DSH 的 read-only/workspace-write 不是强文件读取隔离；其自主工具可能读取额外信息，所以只用于明确授权且通过政治敏感信息筛查的工作区。路由器尽力禁用额外会话日志上传和遥测，并验证相关配置；不能确认额外日志关闭时暂停，只有用户明确单次授权才可使用 DSH，且该次会话不复用。日志设置不能保证 DeepSeek 服务端不记录请求。禁止把真实任务信息、凭据或历史提交到本项目仓库。

模块可在已安装目录中编辑，使用内部管理器的 Build 操作重建 AGENTS.md；安装/升级会以仓库版本覆盖模块并备份。非空 AGENTS.override.md 或生成结果超出 24 KiB 时停止合并，需手动处理。

## 8. 下载到本机运行（可选）

下载仓库 ZIP 或对应入口脚本，在所在目录运行；安装脚本独立下载时会取得必要模块，其余入口使用已安装目录。

| 用途 | Windows | macOS/Linux |
|---|---|---|
| 安装/升级 | `& .\Install.ps1` | `sh ./install.sh` |
| 更新词库 | `& .\Update-Keywords.ps1` | `sh ./update-keywords.sh` |
| 配置维护 | `& .\Schedule-Keywords.ps1` | `sh ./schedule-keywords.sh` |
| 卸载 | `& .\Uninstall.ps1` | `sh ./uninstall.sh` |

无 Bash/Zsh 的 POSIX 环境采用下载后 `sh` 执行。Linux 最小化系统若缺少 curl、tar、awk、grep、sort、iconv 等基础工具，安全降级为 GPT 或手动维护，不安装额外运行时。

## 9. 离线测试

Windows：`pwsh -NoProfile -File tests/test-windows.ps1`；macOS/Linux：`sh tests/test-posix.sh`。测试使用伪造 DSH/API 响应与词库，不请求真实模型，不使用真实密钥。GitHub Actions 对三平台运行这些测试；具体兼容状态以实际测试结果为准。

Windows 隐私预检修复：输入及输出扫描显式使用已安装模块的 `Keywords` 目录；扫描器省略该参数时在脚本正文解析默认路径。路径或必需词库无效时返回 ERROR（30），且 `ReviewApproved` 不能放行 BLOCK 或 ERROR。可分别运行 `powershell.exe -NoProfile -File tests/test-privacy-windows.ps1` 和 `pwsh -NoProfile -File tests/test-privacy-windows.ps1` 回归验证。测试支持 `-TempBase` 指定较短的临时根目录，以避免 Windows PowerShell 5.1 传统路径长度限制。
