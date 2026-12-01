---
name: xmu-bci-server
description: 在 XMU BCI 164 服务器（10.26.42.164）上通过 xmu-bci SSH 别名执行任务：查看环境、传输文件、运行代码、创建 Python 环境、提交和监控 bci-job 训练作业；也用于首次配置 xmu-bci 别名和公钥。用户说“xmu-bci”“164 服务器”“BCI 服务器”时使用。
metadata:
  short-description: 用自然语言操作 XMU BCI 164 服务器
  version: 0.1.1
---

# XMU BCI 164 服务器

把用户的自然语言请求转成服务器上的具体操作，执行并汇报结果。这是一台共享 GPU 服务器，下面的约束是实际操作规则，不是风格建议。

## 首次接触

1. 检查本地别名：`bash scripts/bci.sh check`。
2. 如果别名缺失或不完整，读 [references/first-time-setup.md](references/first-time-setup.md) 并引导用户创建。**绝对不要猜端口**：每个人的 SSH 端口不同，必须让用户在自己的 Hub 环境里查。也绝不要尝试密码登录。
3. 配置完成后验证：`bash scripts/bci.sh check --test`。
4. 如果验证失败，查 [references/server-facts.md](references/server-facts.md) 的错误表。认证失败不要连续重试超过三次；服务器限制 `MaxAuthTries 3`。

`xmu-bci` 是本地 SSH 别名，也是用户指代这台服务器的关键词。端口是每个用户独立的，只存在于用户自己的 Hub 环境和本地 SSH 配置里；环境没启动时 SSH 也不通。

## 运行方式

从本 Skill 所在目录执行下面的命令，或使用 `scripts/bci.sh` 的绝对路径。`bci.sh` 会以登录 shell 执行，`bci-job`、conda 和用户 PATH 都能加载。只读检查可以直接 `ssh xmu-bci '<命令>'`，需要登录环境时用 `bci.sh`。

- `bci.sh check [--test]` — 检查别名；可选测试连接。
- `bci.sh status` — 身份、磁盘、GPU、作业列表。
- `bci.sh run '<shell 命令>'` — 远程执行一条命令。
- `bci.sh run -` — 从 stdin 读一段多行脚本执行。
- `bci.sh put <本地> [远端]` — 上传，默认远端 `/datasets/`。
- `bci.sh get [-r] <远端> [本地]` — 下载。
- `bci.sh job [--dir <远端目录>] <bci-job 参数...>` — 执行 `bci-job`。
- `bci.sh logs <作业名> [行数]` — 截取一段作业日志。

在 Cindy 里，如果可用，优先用 `ssh_exec` 执行远程命令；`bci.sh` 负责传输文件和别名配置。不在 Cindy 里时，两者都用 `bci.sh`。

修改文件前先用一句话说明目标路径。请求含糊时先查看现状再动手。执行后报告远端路径、作业名和下一步可用命令。

## Cindy 的 SSH 工具

如果当前环境提供 Cindy 的 SSH 工具，优先用它们在这台主机上执行命令：

- `ssh_list_hosts` — 确认 `xmu-bci` 已配置，并查看当前状态。
- `ssh_exec` — 执行一条命令，返回 stdout、stderr 和 exitCode。支持 `host`、`command`、可选 `cwd`、`timeoutMs`、`input`。需要登录环境（例如 `bci-job`、conda）时，用 `bash -lc '...'` 包一层。
- 上传下载用 `bci.sh put/get`；`ssh_exec` 不传文件。
- `ssh_exec` 默认 60 秒超时。长任务先提交成 `bci-job`，再轮询状态；不要一直挂着前台命令。
- 如果 `ssh_exec` 返回 `Connection lost before handshake`，说明 Hub 环境没启动或还在启动。先用 Hub 启动环境，不要反复重试。

## 目录约定

`/datasets` 是用户的持久工作区，顶层结构固定为：

```text
/datasets/
├── README.md              # 写清楚每个目录是干什么的、归档规则
├── projects/              # 当前活跃项目，主要工作区
├── data/                  # 可选：跨项目共用的原始数据，只读为主
├── archive/               # 已完成/旧项目归档，必须有
├── scratch/               # 临时缓存、可随时删的东西
└── shared/                # 管理员维护的公共数据集，只读
```

规则：

- `projects/<项目名>/`：当前活跃项目。代码、日志、结果、检查点、Python 环境都放在项目内，例如 `logs/`、`results/`、`checkpoints/`、`env/`。
- `data/`：跨项目共用的原始数据，按只读对待；不要原地修改。派生数据放回项目目录。
- `archive/`：已完成或停用的项目。归档目录建议命名为 `YYYY-MM-DD-<项目名>/`，归档前保留项目 README、依赖锁文件和关键结果。
- `scratch/`：临时缓存，可随时清理。**不要把结果、检查点、唯一副本或长任务日志放这里。**
- `shared/`：`/datasets` 内的公共数据集目录，管理员维护、对本用户只读。不要写入、移动、重命名或删除其中任何内容；需要派生数据就复制到 `projects/` 下。
- `/datasets/README.md`：说明各目录用途和归档规则。首次整理目录或新增归档时更新它。
- Python 环境默认放项目内 `env/`，不要新建顶层 `/datasets/envs`，也不要建在 `/opt/conda`。确需跨项目共享时放 `/datasets/projects/_shared/envs/`。

## 常见请求

| 用户说 | 做什么 |
|---|---|
| “看看服务器 / GPU / 磁盘” | `bci.sh status` |
| “把这个文件传上去 / 拿下来” | `bci.sh put` 或 `bci.sh get`；小文件多先打包 |
| “帮我跑一下这个脚本” | 放到 `/datasets/projects/<项目>/`，再 `bci.sh run 'cd ... && python ...'`；可能超过 30 分钟就提交作业 |
| “提交一个 N 小时的训练” | 脚本放 `/datasets/projects/<项目>/`，用 `bci-job submit ... --time <分钟>`；报告作业名 |
| “训练到哪了 / 看日志” | `bci.sh job list`、`bci.sh job status <名字>`、`bci.sh logs <名字>` |
| “建环境 / 装包” | 按 [references/workflows.md](references/workflows.md#环境与依赖) 操作 |
| “整理 / 归档项目” | 按目录约定移动项目、更新 `/datasets/README.md` |
| “清理旧文件” | 先查看再确认；永远不要删 `/datasets` 根目录 |
| “连不上了” | `bci.sh check --test`，再按错误表判断；不要盲目重试 |

## 硬性约束

- **持久化：** `/datasets` 和 `/home/jovyan` 在环境重启后保留；`/tmp`、`/var/tmp`、`/dev/shm`、`/opt/conda` 不保留。代码、日志、检查点、结果都放 `/datasets`。
- **只读：** `/models` 和 `/datasets/shared`；`shared` 就在 `/datasets` 里，不是独立路径。不要写入、移动、重命名或删除其中的内容。
- **长任务：** 超过 30 分钟必须用 `bci-job`，不要用 `nohup`。环境闲置 1 小时会被回收，后台进程不算活动；作业跑在自己的容器里，不受这个回收影响。
- **作业路径：** 作业脚本必须在 `/datasets` 下，作业工作目录是脚本所在目录；作业挂载 `/datasets`（其中 `/datasets/shared` 只读）和 `/models`（只读）。
- **作业 Python：** 默认用 `/opt/conda/bin/python3`；要用项目环境就传 `--python /datasets/projects/<项目>/env/bin/python`。
- **GPU：** 平台上两张物理 RTX 4090 是共享的。不用 GPU 时及时停环境；不要假设显存独占。
- **无 root：** `sudo`、`su`、`apt` 都不可用。装工具用 `pip --user`，或装进 `/datasets/projects/<项目>/env`。
- **禁止端口转发：** 平台会拒绝。需要下载就在服务器上用 `curl`/`wget`。
- **没有 rsync：** 用 `scp`、`sftp` 或 `tar`；`zip` 也没装，用 `tar`。
- **网络：** 作业容器能访问公网，但访问不了校园内网其他机器和 `docker.io`；镜像用 `quay.io` 或 `ghcr.io`。
- **危险操作：** `rm -rf`、覆盖远端文件、取消作业、改 SSH 配置前必须确认。永远不要删 `/datasets` 根目录、`/models`、`/datasets/shared`；`shared` 只读，不要改里面的任何内容。
- **密钥：** 不要打印、复制或传输私钥；只有 `.pub` 公钥可以给别人看。不要把别人的公钥写进 `authorized_keys`。

## 汇报

- 给出远端路径和作业名，不要只说“完成了”。
- 附一小段证据：状态行、退出码或最后几行日志。
- 需要用户操作时（启动 Hub 环境、确认 host key、粘贴公钥），说清楚在哪里、做什么。
- 命令失败时区分服务器状态（`Connection refused` / `Connection closed`）、网络（`timeout`）、认证（`Permission denied (publickey)`）和路径权限错误。没看到成功输出就不要说成功。

## 参考

- [references/first-time-setup.md](references/first-time-setup.md) — 创建 `xmu-bci` 别名、安装公钥、首次连接和配置排错。
- [references/server-facts.md](references/server-facts.md) — 路径、限制、已装工具、`bci-job` 参数和完整错误表。
- [references/workflows.md](references/workflows.md) — 目录初始化、传输、短任务、作业、环境和归档的具体做法。

