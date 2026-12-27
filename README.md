# DeepSeek Routing Kit v1.4 — 原生跨平台版

本工具的配置管理、关键词筛查、API 配置均仅使用 Windows 原生 PowerShell 或 macOS/Linux 的 POSIX Shell 与系统常用命令；无需额外安装 Node.js、Python 或第三方库。DSH 本身的安装依赖与本工具不同，请优先使用已有桌面版自带 CLI。

## 1. 安装或确认 DeepSeek Harness（DSH）

- 下载官方桌面版或查看官方安装说明：https://github.com/deepseek-ai/deepseek-harness
- Windows 已安装桌面版时，在 Application 菜单选择 Manage dsh Command，安装 CLI 到 PATH；若 PATH 没有 dsh，也可使用默认安装附带的 resources\runtime\cli\bin\dsh.cmd。
- macOS 已安装桌面版时，在 DeepSeek Harness 菜单选择 Manage dsh Command，安装命令；新终端运行 command -v dsh。
- macOS/Linux 已安装 CLI 时，直接使用现有命令，不额外安装运行时。
- 没有桌面 CLI 且需要 DSH npm CLI 时，可自行安装官方要求的 Node.js 版本并运行 npm install -g @deepseek-ai/dsh。Node.js 官方安装页：https://nodejs.org/ 。发行版软件仓库可能较旧，检查 Node.js 版本符合 DSH 官方要求；不要为本工具额外安装 Node.js，也不要随意使用 sudo 修改 npm 全局目录。
- 在终端运行 dsh --version 和 dsh --profile headless --help 检查安装。若当前操作系统/发行版没有可用 DSH、不能联网或无权执行，则规则直接回退到 GPT，不自动下载或安装任何东西。

## 2. 申请 API Key 并一键配置

登录 https://platform.deepseek.com/api_keys 创建 API Key；不要发送到聊天、不要放在命令行参数里。

Windows：安装后，在模块目录打开 PowerShell（Windows PowerShell 5.1 或 PowerShell 7）：

    .\Setup-Api.ps1

macOS/Linux：安装后，在模块目录打开终端：

    sh setup-api.sh

按提示输入密钥，输入不回显。脚本将密钥写入当前用户的独立凭据文件 ~/.config/deepseek-routing/api-key（Unix 权限 0600；Windows 继承当前用户目录 ACL），不写入 AGENTS.md、词库、项目或安装包。它是受本机文件权限保护的明文文件，不是加密密码库；不要同步或上传。Windows 同时尝试设置用户级 DEEPSEEK_API_KEY；重启桌面应用使其继承。macOS/Linux 不修改登录配置，已安装规则会在每次 DSH 调用所在的 Shell 中自动加载环境变量；即使 GUI 不继承终端环境也可工作（前提是允许读取凭据文件）。无需额外启动服务。

如已经配置好 API 环境变量，可以跳过此步骤。只检查状态（不显示密钥）：

    .\Setup-Api.ps1 -Status       # Windows PowerShell
    sh setup-api.sh status       # macOS/Linux

如果希望当前 macOS/Linux 终端手动调用 dsh，可在该终端执行：

    export DEEPSEEK_API_KEY="$(cat "$HOME/.config/deepseek-routing/api-key")"

## 3. 从私有 GitHub 仓库一键安装 / 升级

仓库：https://github.com/Charsine/codex-deepseek-router（Private）。由于私有仓库不能匿名 curl，使用已授权的 Git HTTPS 或 SSH。首次配置可用 Git Credential Manager 登录，或已有 GitHub CLI 时运行 gh auth login，再运行 gh auth setup-git；不要把访问令牌写入命令或脚本。Git 只用于下载，不是运行时依赖。

Windows PowerShell（首次安装和升级共用）：

    $tmp = Join-Path $env:TEMP ("codex-ds-" + [guid]::NewGuid()); git clone --depth 1 https://github.com/Charsine/codex-deepseek-router.git $tmp; if ($LASTEXITCODE -eq 0) { & "$tmp\Install.ps1" -Upgrade }

macOS / Linux：

    tmp=$(mktemp -d) && git clone --depth 1 https://github.com/Charsine/codex-deepseek-router.git "$tmp/repo" && sh "$tmp/repo/install.sh" --upgrade

脚本自动下载最新可获得的上游 CSV，生成本地词库，合并规则并配置每周日 03:00（本地时区）更新。Windows 使用 Task Scheduler（当前用户登录时），macOS 使用 LaunchAgent，Linux 使用用户 crontab；缺少调度能力时保留手动更新方式。下载目录是临时目录，可自行清理。升级备份模块、保留本地词库和其他 AGENTS.md 内容。首次下载失败停止安装；后续更新失败保留已有词库。
如已将 CODEX_HOME 设置为自定义目录，安装、卸载、更新均使用该环境变量；Unix 一键入口不使用 --home 参数。
Windows 安装无需修改系统执行策略或管理员权限。若脚本被阻止，请核验后遵循本机策略。

## 4. 验证

新建 ChatGPT/Codex 本地工作对话，提出不包含敏感话题的普通任务（如整理 TCP 连接流程）。观察 DS 委派、返回及按需复核状态。

也可在本机普通终端用只读模式测试：先确保环境变量已配置（Unix 若需要可执行上面的 export；Windows 重开终端），运行 dsh --profile headless --permission-mode read-only "Reply with DSH_OK"。这项手动测试只使用无敏感数据的固定字符串。

## 5. 后续修改及卸载

默认模块目录：Windows %USERPROFILE%\.codex\prompt-modules\deepseek，macOS/Linux ~/.codex/prompt-modules/deepseek；若设置 CODEX_HOME 则对应改变。

编辑 Modules 中独立 Markdown 后，在该目录运行 Build：

    .\Manage-DeepSeekRules.ps1 -Action Build
    sh manage.sh build

卸载自动生成区块并取消定时任务（在模块目录执行）：

    .\Uninstall.ps1
    sh uninstall.sh

每次 AGENTS.md 更新都有备份，卸载保留其他规则、模块、词库、API Key 及 DSH。非空 AGENTS.override.md 会阻止安装/重建；总文件超过保守 24 KiB 时停止生成而非截断。安装后若修改词库，不需要 Build。

## 6. 词库和失败回退

- Keywords/upstream-review.txt：安装或更新时从上游最新可取得的数据生成，所有词仅用于 REVIEW。仓库不包含固定词表。
- Keywords/local-block-terms.txt、local-review-terms.txt：可选个人自定义词库，每行一词，# 开头为注释；也兼容旧版 block-terms.txt 与 review-terms.txt。更新不覆盖它们。
- 手动更新（在模块目录）：Windows ` .\Update-Keywords.ps1 `；macOS/Linux ` sh update-keywords.sh `。
- 单独配置或移除每周任务：Windows ` .\Schedule-Keywords.ps1 ` / ` .\Schedule-Keywords.ps1 -Remove `；Unix ` sh schedule-keywords.sh ` / ` sh schedule-keywords.sh --remove `。
- 来源：jasonqng/chinese-keywords 的历史研究 CSV，仅下载数据、验证格式和规模后原子替换本地生成词库；不执行上游代码。该数据集不是 DeepSeek 官方词表，且最新上游提交也可能已经过时。
- Windows 检查：.\Test-DeepSeekInput.ps1 -InputFile .\prompt.txt
- macOS/Linux：sh scan.sh -- prompt.txt
- 退出码 0 CLEAR、10 REVIEW、20 BLOCK、30 ERROR；本地原生匹配不调用模型。Unix 缺少 iconv、grep、awk 等基本命令，或输入不是有效的 UTF-8 文本时，直接由 GPT 处理；原生 Unix 不做 Unicode 归一化。
- BLOCK 不额外复核、不传输；REVIEW 只按需结合相关语境；CLEAR 仍执行基本语义判断。任何不确定内容由 GPT 处理。
- DeepSeek 拒答直接 GPT 接管，不重试。网络故障首次失败后最多额外重连三次；一般错误或结果不达标只修正一次。
- 没有合适的本地执行环境、无法配置 API Key、无法安全检查文件、CLI 不可用时，由 GPT 正常完成任务。
- 本工具不是网络防火墙；直接调用其他 API 不会被拦截。任何词库都不能保证完全覆盖。
- 初始词库参考研究资料：https://github.com/citizenlab/chat-censorship 、https://github.com/jasonqng/chinese-keywords 。不要直接导入所有历史词汇作为硬拦截。

## 7. 卸载 API 配置（如确有需要）

卸载分流规则不会删除密钥。若不再需要 DSH，可通过系统环境变量设置删除 Windows 用户级 DEEPSEEK_API_KEY，并手动删除当前用户的 ~/.config/deepseek-routing/api-key 文件；如存在其他 DeepSeek 应用，请先确认不会影响其使用。Unix 当前终端可执行 unset DEEPSEEK_API_KEY。需要彻底废弃密钥时，在 DeepSeek 开放平台撤销该 Key。

