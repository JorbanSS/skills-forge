# XMU BCI 164 服务器事实

从学生手册提炼（手册核验时间 2026-09-22/23）。这些是操作约束；如果线上行为和这里冲突，先报告差异，不要默默绕过。

## 访问

| 项 | 值 |
|---|---|
| Hub | <https://xmu-bci-jupyter.duckdns.org/> |
| SSH 主机 | `10.26.42.164`（和 `xmu-bci-jupyter.duckdns.org` 是同一台） |
| SSH 用户 | `jovyan` |
| SSH 端口 | 每个用户不同、固定；必须在运行中的 Hub 环境里查 |
| 认证 | 只支持公钥；密码登录已禁用 |
| 网络 | 校内网或厦大 VPN |
| 端口转发 | 禁用 |
| SSH 限制 | `MaxAuthTries 3`、`LoginGraceTime 30` |

在 Hub 终端查端口：

```bash
env | grep "^SSH_$(echo $JUPYTERHUB_USER | tr a-z A-Z | tr - _)_SERVICE_PORT="
```

环境必须已经启动。环境停止或还在启动时，SSH 不可用。主动停止环境会同时杀掉 SSH 会话和前台进程。

## Hub 环境配置

| 用途 | 选哪个 |
|---|---|
| 写代码、调试、读数据 | **VS Code CPU-only（多人编辑推荐）** |
| 跑 CUDA 训练 | **PyTorch CUDA + VS Code + RTX 4090** |
| 轻量 Notebook + GPU | **轻量 Notebook + VS Code + RTX 4090** |

物理上只有两张 RTX 4090。平台把每张卡切成 10 份发放，最多同时有 20 个 GPU 环境，彼此抢算力和显存。每个环境看到 1 张卡、24 GiB 显存，但不是独占。不用 GPU 时及时停环境。

## 目录结构

`/datasets` 是用户自己的持久 NFS 目录，顶层结构固定：

```text
/datasets/
├── README.md              # 目录用途、归档规则
├── projects/              # 当前活跃项目
├── data/                  # 跨项目共用的原始数据，只读为主
├── archive/               # 已完成/旧项目
├── scratch/               # 临时缓存，可随时删
└── shared/                # 管理员维护的公共数据集（只读）
```

`shared/` 是 `/datasets` 内的子目录，对本用户只读：不要修改、移动、重命名或删除里面的任何内容。

| 路径 | 可写 | 环境停止后 | 用途 |
|---|---|---|---|
| `/datasets/projects/` | 是 | 保留 | 活跃项目；代码、日志、结果、检查点、环境都在项目内 |
| `/datasets/data/` | 是（按约定只读） | 保留 | 跨项目原始数据；不要原地修改 |
| `/datasets/archive/` | 是 | 保留 | 已完成/旧项目；建议 `YYYY-MM-DD-<项目名>/` |
| `/datasets/scratch/` | 是 | 保留但可清理 | 临时缓存；不要放结果、检查点、唯一副本 |
| `/datasets/README.md` | 是 | 保留 | 说明各目录用途和归档规则 |
| `/home/jovyan` | 是 | 保留 | 代码、notebook、git 仓库、配置 |
| `/datasets/shared` | 否 | — | `/datasets` 内的公共数据集，只读 |
| `/models` | 否 | — | 公共预训练模型，只读 |
| `/tmp`、`/var/tmp`、`/dev/shm` | 是 | 不保留 | 真正的临时文件 |
| `/opt/conda` | 是 | 不保留 | 只用于装包；容器重建会还原 |

`/datasets` 就是用户自己的目录本身，没有 `/datasets/<用户名>` 这一层。其他同学的数据不会挂进来。存储池约 164 TiB，没有单人配额；大文件请自觉。

数据共享：`/datasets/shared` 位于 `/datasets` 内，由管理员维护并对学生只读；不要修改、移动或删除其中任何内容，也不能在里面创建目录。要共享就找管理员发布。一次性小文件可以用 `scp` 或 Git，不要把别人的公钥加进 `authorized_keys`。

## 运行时与工具

- Ubuntu 容器，用户 `jovyan`（uid 1000），没有 root。`sudo`、`su`、`apt` 都被禁止。
- 已装：Python 3、conda 24.9.2、mamba、pip、git 2.43.0、node/npm、wget、curl、tar、scp、sftp、ssh、nohup、setsid。
- PyTorch 2.5.0+cu121；GPU 环境里 `torch.cuda.is_available()` 为 true。
- 未装：uv、pipx、micromamba、rsync、rclone、zip、tmux、screen、vim、htop、jq、setfacl。
- 用户级工具用 `pip install --user`；项目环境放项目内 `env/`，不要建在 `/opt/conda`，也不要新建顶层 `/datasets/envs`。
- 清华 PyPI 镜像通常更快：`--index-url https://pypi.tuna.tsinghua.edu.cn/simple`。

## Python 环境与依赖

环境放在项目内，例如 `/datasets/projects/eeg/env`。

Conda：

```bash
conda create -y -p /datasets/projects/eeg/env python=3.11
/datasets/projects/eeg/env/bin/pip install --index-url https://pypi.tuna.tsinghua.edu.cn/simple numpy torch
```

在 NFS 上建 conda 环境大约 1–2 分钟，不要中途 Ctrl-C。中断后目录可能是半成品（没有 `bin/python`），删掉重建：

```bash
rm -rf /datasets/projects/eeg/env
```

uv（更快）：

```bash
pip install --user uv
UV_LINK_MODE=copy ~/.local/bin/uv venv /datasets/projects/eeg/env --python 3.11
~/.local/bin/uv pip install --python /datasets/projects/eeg/env/bin/python \
  --index-url https://pypi.tuna.tsinghua.edu.cn/simple numpy torch
```

`UV_LINK_MODE=copy` 可以避开 NFS 上的 hardlink 警告。`~/.local/bin` 可能不在 PATH 里，用完整路径。

锁定依赖：

```bash
/datasets/projects/eeg/env/bin/pip freeze > /datasets/projects/eeg/requirements.lock.txt
```

把 Git commit、数据路径和锁文件一起记录。确需跨项目共享环境时放 `/datasets/projects/_shared/envs/<名字>`。

## 闲置回收与长任务

| 参数 | 值 |
|---|---|
| 闲置阈值 | 3600 秒（1 小时） |
| 检查间隔 | 600 秒（10 分钟） |
| 最大存活 | 0（不启用） |
| 回收范围 | 只回收环境 Pod；`/datasets` 数据保留 |

“活动”指的是**到达 Hub 的请求**，不是 CPU 忙不忙，也不是后台进程。`nohup` 跑训练不会阻止回收；一小时没有 Hub 请求，Pod 会被回收，进程被杀。

规则：

- 几分钟的短任务可以直接在环境里跑。
- 超过 30 分钟的任务必须用 `bci-job`。作业跑在自己的容器里，不受交互环境闲置回收影响。
- 检查点和结果写 `/datasets`，不要写 `/tmp`。
- 用户主动停止环境也会杀掉前台和 `nohup` 进程。

## bci-job

```bash
bci-job help
bci-job list
bci-job status <名字>
bci-job logs <名字>
bci-job cancel <名字>
bci-job images
bci-job submit <脚本> [参数]
```

提交参数：

| 参数 | 含义 | 默认 |
|---|---|---|
| `--gpu N` | 要几张卡 | `1` |
| `--cpu N` | CPU 核数 | `2` |
| `--mem SIZE` | 内存，例如 `16Gi` | `8Gi` |
| `--time MINUTES` | 最长运行分钟数 | `1440`（24 小时） |
| `--name NAME` | 作业名 | 从脚本名生成 |
| `--python PATH` | Python 解释器 | `/opt/conda/bin/python3` |
| `--env KEY=VALUE` | 环境变量，可重复 | — |
| `--image IMAGE` | 镜像 | `quay.io/jupyter/pytorch-notebook:cuda12-python-3.11` |

作业约束：

- 脚本必须在 `/datasets` 下。作业挂载 `/datasets`、`/datasets/shared`（只读）和 `/models`（只读）；脚本所在目录就是作业工作目录。
- 用项目环境时传 `--python /datasets/projects/<项目>/env/bin/python`；路径必须在 `/datasets` 下。
- 作业会排队；`QuotaReserved=False Pending insufficient quota for nvidia.com/gpu` 是在等 GPU，不是报错。
- 作业可能被 `--time` 限制或更高优先级作业打断；打断后从头跑，不会自动续跑，所以必须定期存检查点。
- 镜像只能用 `quay.io` 或 `ghcr.io`；`docker.io` 不通，会卡在 `ImagePullBackOff`。
- 作业容器能访问公网，但访问不了校园内网其他机器和 `docker.io`。

示例：

```bash
cd /datasets/projects/eeg
bci-job submit train.py --gpu 1 --time 480 --name eeg-01 \
  --python /datasets/projects/eeg/env/bin/python
```

## 文件传输

- 只走 SSH：`scp`、`sftp`，或 VS Code Remote-SSH 拖拽。没有 FTP。
- 配好 `xmu-bci` 别名后，端口从 SSH 配置里读，不要手动加 `-P`。
- 没有别名时，`scp`/`sftp` 用大写 `-P <端口>`；`ssh` 用小写 `-p`。
- 没有 `rsync`。用 `scp`、`sftp` 或 `tar`。
- 小文件很多时，本地先打包，上传一个压缩包，再在服务器上解开。
- 公开大数据集优先在服务器上用 `wget -c` 或 `curl -LO` 下载，通常比本地中转快。
- 服务器能 clone GitHub，也能访问公共包索引。

## 错误表

| 现象 | 含义 | 处理 |
|---|---|---|
| `Connection refused` | 环境停止或没启动 | 去 Hub 启动，等 1–3 分钟 |
| `Connection closed` / `kex_exchange_identification` | TCP 通了但 SSH 服务没准备好 | 环境可能没启动或还在启动；已启动就核对端口 |
| 超时 / 卡住 | 不在校内网或 VPN | 连厦大 VPN |
| `Permission denied (publickey)` | 公钥缺失或权限不对 | 重做公钥配置 |
| 一直提示输密码 | 密码登录已禁用 | 修公钥；不要输入密码 |
| `Host key verification failed` | 环境重建，host key 变了 | 删掉旧 known_hosts 记录，重新确认 |
| `MaxAuthTries` / 认证失败过多 | 单次连接超过 3 次认证 | 停止重试；修公钥或配 `IdentitiesOnly` |
| `port forwarding failed` | 端口转发被禁止 | 在服务器上用 `curl`/`wget` |
| `Read-only file system` | 写了 `/models` 或 `/datasets/shared` | 写到 `/datasets` 或 `/home/jovyan` |
| `No space left on device` | 存储池满 | 看 `df -h /datasets`，清理或归档 |
| `bci-job: command not found` | 非交互 shell 没加载登录环境 | 用 `scripts/bci.sh` 或 `source ~/.profile` |
| 作业里 `ModuleNotFoundError` | 作业用了默认 Python，不是项目环境 | 加 `--python /datasets/projects/<项目>/env/bin/python` |
| `can't open file '/home/jovyan/...'` | 脚本不在 `/datasets` 下 | 移到 `/datasets/projects/<项目>/` |
| `ImagePullBackOff` 且用 `docker.io` | Docker Hub 不通 | 换 `quay.io` 或 `ghcr.io` 镜像 |
| 作业 `Pending` 且 `insufficient quota` | 在等 GPU | 等待，不是报错 |
| `conda create` 被中断 | 半成品环境没有 `bin/python` | `rm -rf` 环境目录后重建 |
| `Operation not permitted` | 本地沙箱/防火墙挡了出站 SSH | 换有网络权限的环境；检查 VPN |

## 安全

- 不要打印、复制或传输私钥；只有 `.pub` 公钥可以共享。
- 不要把别人的公钥加进 `authorized_keys`。
- 不要把账号借给别人；`/datasets` 里是用户自己的数据。
- 不要写 `/models` 或 `/datasets/shared`。
- 不要用 `sudo`、`su`、`apt`。
- 删除数据、覆盖文件、取消作业前必须确认。
- 不要长期占着闲置 GPU 环境；作业确实不需要了再取消。

