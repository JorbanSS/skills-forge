# 首次配置：xmu-bci 别名和公钥

当 `scripts/bci.sh check` 提示别名缺失或不完整，或者 SSH 报 `Permission denied (publickey)` 时，按本文操作。

目标有两个：在本机建一个名为 `xmu-bci` 的 SSH 配置项，并把用户的公钥写进服务器的 `~/.ssh/authorized_keys`。服务器**只认公钥，不认密码**。

## 0. 前提

- 用户有 <https://xmu-bci-jupyter.duckdns.org/> 的 JupyterHub 账号。
- 用户在校内网，或已经连上厦大 VPN。`10.26.42.164` 是内网地址。
- 用户已经在 Hub 里启动环境。环境停止时 SSH 不通；首次启动大约 1–3 分钟。

## 1. 检查本地别名

在 Skill 目录执行：

```bash
bash scripts/bci.sh check
```

配置正常的输出类似下面这样（端口只是示例占位，实际以用户自己的为准）：

```text
别名: xmu-bci
  主机: 10.26.42.164
  用户: jovyan
  端口: <用户的端口>
  身份文件: /Users/you/.ssh/id_ed25519
别名配置正常。
```

如果提示别名缺失，继续下一步。如果提示主机或端口不匹配，修改已有的 `Host xmu-bci` 块，不要再追加一个重复的。

## 2. 查用户自己的 SSH 端口

**端口每个人不同、固定不变，而且必须从运行中的 Hub 环境里读。** 不要按规律猜，也不要抄别人的端口；连错端口可能进到别人的环境。

在 Hub 的终端里（VS Code Web 终端或 JupyterLab Terminal）执行：

```bash
env | grep "^SSH_$(echo $JUPYTERHUB_USER | tr a-z A-Z | tr - _)_SERVICE_PORT="
```

输出格式是：

```text
SSH_<用户名大写>_SERVICE_PORT=<用户的端口>
```

等号后面的数字就是端口。命令没有输出，说明环境没启动，或者当前不在 Hub 环境里；先启动环境再查。

让用户把那个数字发过来。不要从用户名推断，也不要使用其他同学的端口。

## 3. 创建别名

### 方式 A：用脚本写入

用户确认端口后执行：

```bash
bash scripts/setup_alias.sh --write --port <用户的端口>
```

脚本会：

- 先备份 `~/.ssh/config`；
- 已有 `Host xmu-bci` 时拒绝重复追加；
- 把 `~/.ssh` 设为 `700`、`~/.ssh/config` 设为 `600`；
- 写入后打印实际生效的配置。

如果用户想手动改，用方式 B。

### 方式 B：手动添加

在 `~/.ssh/config` 末尾追加（把 `<用户的端口>` 换成刚查到的数字）：

```sshconfig
Host xmu-bci
  HostName 10.26.42.164
  User jovyan
  Port <用户的端口>
  IdentityFile ~/.ssh/id_ed25519
  ServerAliveInterval 60
  ServerAliveCountMax 3
```

然后：

```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/config
```

`xmu-bci-jupyter.duckdns.org` 是同一台机器；只有用户网络能正常解析时才把它当 `HostName`，默认用 IP 更稳。

如果 `~/.ssh/id_ed25519` 不存在，可以先看下一节生成，或者删掉 `IdentityFile` 那行，让 SSH 用默认密钥。

VS Code Remote-SSH 也能用同一个配置项：装 Remote-SSH 扩展，选 `xmu-bci`，打开 `/home/jovyan`。

## 4. 在服务器上安装公钥

### 4.1 本地生成密钥（已有就跳过）

在用户自己的电脑上：

```bash
ssh-keygen -t ed25519 -C "yourname@bci164"
```

连续按三次回车：默认路径、空密码短语、再次确认。空密码短语对自动化最省事；设了密码短语更安全，但每次非交互使用前都要加载到 ssh-agent。

如果密钥有密码短语，先加载：

```bash
ssh-add ~/.ssh/id_ed25519
```

查看**公钥**：

```bash
cat ~/.ssh/id_ed25519.pub
```

整行以 `ssh-ed25519` 开头。以 `-----BEGIN OPENSSH PRIVATE KEY-----` 开头的是私钥，**绝对不能**贴给任何人。

### 4.2 在 Hub 环境里写入公钥

在 Hub 终端里，把整行公钥替换到单引号里：

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
echo '<粘贴整行公钥>' >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

检查：

```bash
wc -l ~/.ssh/authorized_keys
tail -1 ~/.ssh/authorized_keys
```

行数必须大于 0，最后一行必须和公钥一致。如果是 0，说明没写进去，重做一遍。

注意：

- `~/.ssh` 在 NFS 上，环境重启不会丢。
- 每台设备可以各放一把公钥，一行一个。
- 不要把别人的公钥加进来，那等于把环境借给别人。
- 换电脑时重新生成一对密钥，把新的公钥追加进去；不要复制私钥。

## 5. 首次连接和验证

第一次连接会提示确认 host key。让用户手动跑一次：

```bash
ssh xmu-bci
```

看到提示时输入 `yes`，然后 `exit`。之后非交互命令才能正常用：

```bash
bash scripts/bci.sh check --test
```

期望输出：

```text
OK:jovyan@<容器主机名>
```

如果环境重建后 host key 变了，删掉旧记录再连：

```bash
ssh-keygen -R "[10.26.42.164]:<用户的端口>"
ssh xmu-bci
```

## 6. 配置排错

| 现象 | 含义和处理 |
|---|---|
| `Connection refused` | Hub 环境停止或还没启动。去 Hub 启动，等 1–3 分钟再试。 |
| `Connection closed` / `kex_exchange_identification` | TCP 通了，但 SSH 服务还没准备好。环境可能没启动或还在启动；如果已启动，核对端口是否是这个用户的。 |
| 卡住 / 超时 | 不在校内网，也没连厦大 VPN。连 VPN 再试。 |
| `Permission denied (publickey)` | 公钥没写进 `~/.ssh/authorized_keys`，或者权限不对。重做 4.2，并检查 `chmod 700 ~/.ssh`、`chmod 600 ~/.ssh/authorized_keys`。 |
| 一直提示输密码 | 平台不支持密码登录。说明公钥没生效，重做第 4 节。 |
| `Host key verification failed` | 环境重建过，host key 变了。删掉旧记录，重新确认一次。 |
| `Too many authentication failures` / `MaxAuthTries` | 不要再重试。修好公钥，或用正确的 `IdentityFile` 配 `IdentitiesOnly yes`。服务器每次连接最多试 3 次认证。 |
| `port forwarding failed` | 平台禁止端口转发。需要下载就在服务器上用 `curl`/`wget`。 |
| `Operation not permitted` | 本地沙箱或防火墙挡了出站 SSH，不一定是服务器问题。换有网络权限的环境，或检查 VPN。 |
| 别名存在但主机/端口不对 | 修改已有的 `Host xmu-bci` 块。不要追加重复项；OpenSSH 用第一个匹配到的值。 |
| `bci-job: command not found` | 非交互 shell 没加载登录环境。用 `scripts/bci.sh`，或先 `source ~/.profile`。 |

## 7. 不要做的事

- 不要猜端口，也不要抄别人的端口。
- 不要尝试密码登录，平台已经禁用。
- 不要把私钥贴到聊天、文件或命令里。
- 不要把别人的公钥写进 `authorized_keys`。
- 不要开端口转发，平台会拒绝。
- 认证失败三次后不要继续重试，先把公钥问题修好。

