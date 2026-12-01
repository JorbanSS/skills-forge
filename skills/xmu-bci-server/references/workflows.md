# 常用操作

都从本 Skill 目录执行；`scripts/bci.sh` 是 `SKILL.md` 里的包装脚本。远端路径一律用绝对路径。

## 初始化目录

第一次整理 `/datasets` 时执行。已有目录不会被覆盖；`README.md` 只在不存在时创建。

如果 `/datasets/README.md` 已存在，先读一遍，只补充缺失的目录说明和归档规则，不要覆盖用户已有内容。

```bash
bash scripts/bci.sh run - <<'REMOTE'
set -eu
mkdir -p /datasets/projects /datasets/data /datasets/archive /datasets/scratch
if [ ! -f /datasets/README.md ]; then
  cat > /datasets/README.md <<'DOC'
# /datasets 目录说明

| 目录 | 用途 | 规则 |
|---|---|---|
| `projects/` | 当前活跃项目 | 每个项目一个子目录；代码、日志、结果、检查点、环境都放项目内 |
| `data/` | 跨项目共用的原始数据 | 默认只读；派生数据放回项目目录 |
| `archive/` | 已完成/旧项目 | 目录名用 `YYYY-MM-DD-<项目名>/`；归档前保留 README、依赖锁文件和关键结果 |
| `scratch/` | 临时缓存 | 可随时删除；不要放结果、检查点、唯一副本或长任务日志 |

## 归档规则

1. 项目结束时，先确认没有运行中的作业。
2. 在项目内补 README、依赖锁文件和结果说明。
3. 把整个项目移动到 `archive/YYYY-MM-DD-<项目名>/`。
4. 归档后不要在 `projects/` 留空壳或重复副本。
DOC
fi
echo "目录已就绪：/datasets/{projects,data,archive,scratch}"
REMOTE
```

新建项目时建在 `/datasets/projects/<项目名>/`，并在项目里放：

```text
<项目名>/
├── README.md          # 项目目标、数据来源、运行方法
├── code/              # 或直接把代码放项目根目录
├── logs/
├── results/
├── checkpoints/
└── env/               # Python 环境
```

## 查看服务器

```bash
bash scripts/bci.sh status
```

会打印身份、`/datasets` 容量、GPU 信息和 `bci-job list`。如果 `bci-job` 不在 PATH 里，包装脚本会加载登录环境；还不行就先 `source ~/.profile`。

按需检查：

```bash
bash scripts/bci.sh run 'df -h /datasets'
bash scripts/bci.sh run 'nvidia-smi'
bash scripts/bci.sh run 'ls -la /datasets'
bash scripts/bci.sh run 'du -sh /datasets/projects/* 2>/dev/null | sort -h | tail -20'
```

`du` 在大目录上可能很慢，优先看具体项目，不要每次都扫整个 `/datasets`。

## 上传和下载

单个文件：

```bash
bash scripts/bci.sh put ./train.py /datasets/projects/eeg/train.py
bash scripts/bci.sh get /datasets/projects/eeg/results/metrics.json ./
```

目录：

```bash
bash scripts/bci.sh put ./my-project /datasets/projects/
bash scripts/bci.sh get -r /datasets/projects/eeg/results ./downloads/
```

小文件很多时先打包：

```bash
tar czf my-project.tar.gz ./my-project
bash scripts/bci.sh put ./my-project.tar.gz /datasets/projects/
bash scripts/bci.sh run 'cd /datasets/projects && tar xzf my-project.tar.gz'
```

把结果目录打包下载：

```bash
bash scripts/bci.sh run 'cd /datasets/projects && tar czf /datasets/scratch/eeg-results.tar.gz eeg/results'
bash scripts/bci.sh get /datasets/scratch/eeg-results.tar.gz ./
```

注意：

- `scp` 不支持断点续传。公开大文件优先在服务器上用 `wget -c`。
- 没有 `rsync`。
- 覆盖远端已有文件前必须确认。
- `/datasets/scratch` 可能被清理，打包后尽快下载。

## 跑短任务

几分钟能跑完的脚本，放项目目录直接跑。用包装脚本的 stdin 模式可以避免本地引号问题：

```bash
bash scripts/bci.sh run - <<'REMOTE'
set -eu
mkdir -p /datasets/projects/demo
cat > /datasets/projects/demo/hello.py <<'PY'
import sys
import torch
print("python:", sys.version.split()[0])
print("torch:", torch.__version__, "cuda:", torch.cuda.is_available())
PY
cd /datasets/projects/demo && python hello.py
REMOTE
```

也可以先本地写好再上传：

```bash
bash scripts/bci.sh put ./train.py /datasets/projects/demo/train.py
bash scripts/bci.sh run 'cd /datasets/projects/demo && python train.py'
```

可能超过 30 分钟就停下，改用作业。前台 SSH 命令会随环境停止或回收一起死。

## 提交作业

超过 30 分钟，或者用户想关掉浏览器让任务继续跑，就用作业。

1. 把脚本和数据放到 `/datasets/projects/<项目>/`。
2. 在脚本目录提交，保证相对路径可用：

```bash
bash scripts/bci.sh run - <<'REMOTE'
set -eu
cd /datasets/projects/demo
bci-job submit train.py \
  --gpu 1 \
  --cpu 4 \
  --mem 16Gi \
  --time 480 \
  --name demo-01 \
  --python /datasets/projects/demo/env/bin/python
REMOTE
```

`--time` 单位是分钟：480 = 8 小时。纯 CPU 作业写 `--gpu 0`。项目环境没建好时不要传 `--python`，否则作业会找不到解释器。

3. 报告作业名和下一步命令：

```bash
bash scripts/bci.sh job status demo-01
bash scripts/bci.sh logs demo-01 80
```

作业检查清单：

- 脚本必须在 `/datasets` 下，否则提交会被拒绝。
- 作业工作目录是脚本所在目录。
- 作业挂载 `/datasets`、`/datasets/shared`（只读）和 `/models`（只读）。
- 结果和检查点写 `/datasets/projects/<项目>/results`、`/datasets/projects/<项目>/checkpoints`。
- 作业可能被时间上限或抢占打断，必须定期存检查点。
- 作业会排队；`Pending` + `insufficient quota` 是在等 GPU，不是报错。

## 查看和取消作业

```bash
bash scripts/bci.sh job list
bash scripts/bci.sh job status demo-01
bash scripts/bci.sh logs demo-01 80
```

`bci.sh logs` 只截取一段（约 10 秒，最后 80 行）。用户想实时跟日志，可以在终端里跑 `bci-job logs <名字>`；Ctrl-C 只是停止查看，不会杀作业。

取消前必须确认：

```bash
bash scripts/bci.sh job cancel demo-01
```

## 环境与依赖

环境放项目内 `/datasets/projects/<项目>/env`，这样环境重启、换 profile 都还在。不要建在 `/opt/conda`，也不要新建顶层 `/datasets/envs`。

### Conda

```bash
bash scripts/bci.sh run 'conda create -y -p /datasets/projects/eeg/env python=3.11'
```

NFS 上大约 1–2 分钟，不要中断。中断后删掉重建：

```bash
bash scripts/bci.sh run 'rm -rf /datasets/projects/eeg/env'
```

用项目环境自己的 pip：

```bash
bash scripts/bci.sh run '/datasets/projects/eeg/env/bin/pip install --index-url https://pypi.tuna.tsinghua.edu.cn/simple numpy torch'
```

### uv

uv 没预装，但装起来很快：

```bash
bash scripts/bci.sh run 'pip install --user uv'
bash scripts/bci.sh run 'UV_LINK_MODE=copy ~/.local/bin/uv venv /datasets/projects/eeg/env --python 3.11'
bash scripts/bci.sh run '~/.local/bin/uv pip install --python /datasets/projects/eeg/env/bin/python --index-url https://pypi.tuna.tsinghua.edu.cn/simple numpy torch'
```

`UV_LINK_MODE=copy` 可以避开 NFS 上的 hardlink 警告。`~/.local/bin` 可能不在 PATH 里，用完整路径。

### 锁定依赖

```bash
bash scripts/bci.sh run '/datasets/projects/eeg/env/bin/pip freeze > /datasets/projects/eeg/requirements.lock.txt'
```

把 Git commit、数据路径和锁文件一起记录。

### 装用户级工具

```bash
bash scripts/bci.sh run 'pip install --user <包名>'
```

不要用 `apt`，需要 root。

## 在服务器上下载公开数据

服务器通常比本地中转快，公开数据直接下：

```bash
bash scripts/bci.sh run 'mkdir -p /datasets/data/<数据集名> && cd /datasets/data/<数据集名> && wget -c https://example.com/dataset.tar.gz'
```

或者：

```bash
bash scripts/bci.sh run 'cd /datasets/data/<数据集名> && curl -LO https://example.com/dataset.tar.gz'
```

代码仓库放项目目录：

```bash
bash scripts/bci.sh run 'cd /datasets/projects && git clone https://github.com/<owner>/<repo>.git'
```

`/datasets/data` 按只读对待，解压或派生数据尽量放项目目录。作业容器能访问公网，但访问不了校园内网其他机器和 `docker.io`。

## 归档和清理

先看项目占用：

```bash
bash scripts/bci.sh run 'du -sh /datasets/projects/* 2>/dev/null | sort -h | tail -20'
```

归档项目（把 `my-project` 换成实际名字；执行前确认没有运行中的作业）：

```bash
bash scripts/bci.sh run - <<'REMOTE'
set -eu
name=my-project
stamp=$(date +%F)
test -d "/datasets/projects/$name"
mkdir -p /datasets/archive
mv "/datasets/projects/$name" "/datasets/archive/$stamp-$name"
echo "已归档到 /datasets/archive/$stamp-$name"
REMOTE
```

归档前在项目里保留 README、`requirements.lock.txt` 和关键结果；归档后在 `/datasets/README.md` 里记录规则或变更。

清理 `scratch` 前先看内容：

```bash
bash scripts/bci.sh run 'find /datasets/scratch -mindepth 1 -maxdepth 2 -print | head -50'
```

用户确认后再删：

```bash
bash scripts/bci.sh run 'find /datasets/scratch -mindepth 1 -maxdepth 1 -exec rm -rf {} +'
```

永远不要删 `/datasets` 本身、`/models` 或 `/datasets/shared`。归档是可追溯的，删除不是；优先归档，不要直接删项目。

## 连接排错

先跑：

```bash
bash scripts/bci.sh check --test
```

然后按结果判断：

- `Connection refused`：Hub 环境停止或没启动。去 Hub 启动，等 1–3 分钟。
- `Connection closed` / `kex_exchange_identification`：TCP 通了但 SSH 没准备好。环境可能没启动或还在启动；已启动就核对端口。
- 超时：连厦大 VPN，或接入校园网。
- `Permission denied (publickey)`：公钥缺失或权限不对，按 `references/first-time-setup.md` 处理。
- 一直提示输密码：密码登录禁用，不要重试；修公钥。
- `Host key verification failed`：环境重建，host key 变了；删旧记录再连。
- `MaxAuthTries`：三次失败后停止；修公钥或配 `IdentitiesOnly yes`。
- `Operation not permitted`：本地沙箱或防火墙挡了出站 SSH；换有网络权限的环境。
- `bci-job: command not found`：用 `scripts/bci.sh`（登录 shell），或先 `source ~/.profile`。
- `Read-only file system`：写到 `/models` 或 `/datasets/shared` 了；改写到 `/datasets/projects`。

认证失败不要连续重试。服务器每次连接只给三次机会，越试越难判断真正的问题。

