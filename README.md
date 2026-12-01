# Skills-Forge

`skills-forge` 是本人创建并维护的多 Skill 仓库，收录可独立安装的 Codex / Cindy Skills。每个 Skill 一个目录，目录名就是 Skill 名；既可以单独安装，也可以一次安装多个。

## 已收录 Skills

| Skill | 版本 | 说明 |
|---|---|---|
| `xmu-bci-server` | `0.1.1` | 通过 `xmu-bci` SSH 别名，用自然语言操作 XMU BCI 164 服务器：查看环境、传输文件、运行代码、创建 Python 环境、提交和监控 `bci-job` 训练作业。 |

## 安装方式

### npx（Codex CLI）

需要 Node.js 22.20+，仓库需要已公开在 GitHub。

```bash
npx skills add JorbanSS/skills-forge -l
npx skills add JorbanSS/skills-forge --skill xmu-bci-server -g -a codex
npx skills add JorbanSS/skills-forge --skill '*' -g -a codex
```

- `-l` 只列出仓库里的 Skill，不安装。
- `-g` 装到用户级 `~/.agents/skills/`，所有项目可用；不加则装到当前项目的 `.agents/skills/`。
- `-a codex` 指定 Codex；不指定会进入交互选择。
- 升级已安装的 Skill：`npx skills update -g`。

Cindy 读取的是自己的 Skill 目录，npx 不会写入那里。Cindy 用户用下面的 `cp` 方式，或者把 npx 装好的目录链接过去：

```bash
ln -s "$HOME/.agents/skills/xmu-bci-server" \
  "$HOME/Library/Application Support/Cindy/codex-home/skills/"
```

### 本地目录（Cindy 与无 Node 环境）

安装单个 Skill：

```bash
# Cindy
cp -R skills/xmu-bci-server "$HOME/Library/Application Support/Cindy/codex-home/skills/"

# Codex CLI
cp -R skills/xmu-bci-server "${CODEX_HOME:-$HOME/.codex}/skills/"
```

从 GitHub 安装，`--path` 可一次传多个：

```bash
python3 "${CODEX_HOME:-$HOME/.codex}/skills/.system/skill-installer/scripts/install-skill-from-github.py" \
  --repo JorbanSS/skills-forge \
  --path skills/xmu-bci-server
```

本地一次安装全部：

```bash
cp -R skills/* "${CODEX_HOME:-$HOME/.codex}/skills/"
```

安装后下一轮对话可用。

## 仓库约定

本节面向维护者和 AI，新增或修改 Skill 时按这里的规则执行。

### 目录结构

```text
.
├── README.md
├── .gitignore
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        ├── references/
        ├── scripts/
        └── agents/
```

- 一个 Skill 一个目录，目录名就是 Skill 名。
- 每个 Skill 自包含：文档、脚本、参考资料都放在自己的目录里，不依赖仓库根目录。
- 不在 Skill 里再嵌套 Skill；多 Skill 仓库的根目录不放 `SKILL.md`。

### 命名

- 目录名与 `SKILL.md` frontmatter 的 `name` 一致。
- 只用小写字母、数字和连字符；单词之间用 `-` 分隔，例如 `xmu-bci-server`。
- 不使用下划线、空格或中文目录名。

### SKILL.md

- 必须有 frontmatter：

  ```yaml
  ---
  name: xmu-bci-server
  description: 这个 Skill 做什么、什么时候使用
  metadata:
    short-description: 一句话说明
    version: 0.1.0
  ---
  ```

- `description` 写清楚触发条件，不要只堆功能清单。
- 主体只放执行时必需的规则；长流程、错误表和示例放 `references/`。
- 链接使用 Skill 目录内的相对路径，例如 `references/workflows.md`。
- 只写能改变执行决策的信息，避免重复和空泛的步骤说明。

### 可选目录

- `references/`：长文档、错误表、操作流程和领域事实。
- `scripts/`：可复用的确定性脚本；脚本要可执行，并至少通过语法检查。
- `agents/openai.yaml`：界面显示名和简短说明。

### 版本

- 使用 SemVer：`MAJOR.MINOR.PATCH`。
- 首次发布用 `0.1.0`；行为变化升 minor，修复升 patch。
- 更新版本时同时修改 `SKILL.md` 的 `metadata.version` 和本 README 的表格。

### 校验

```bash
python3 "${CODEX_HOME:-$HOME/.codex}/skills/.system/skill-creator/scripts/quick_validate.py" skills/<skill-name>
```

- 新增或修改后运行校验器。
- 有脚本的 Skill 至少运行 `bash -n` 或对应语言的语法检查。
- 新增 Skill 后更新“已收录 Skills”表格，版本与 `metadata.version` 保持一致。

### 安全与边界

- 不提交私钥、token、密码、账号信息或个人 SSH 端口；需要端口时，让用户从自己的环境里查。
- 不提交不是 Skills 的本地参考资料，在 `.gitignore` 中忽略。
- 不写死个人本机路径；服务器约定路径（如 `/datasets`）可以写。
- 不在 Skill 中执行与任务无关的破坏性操作；删除、覆盖、取消作业前必须确认。

