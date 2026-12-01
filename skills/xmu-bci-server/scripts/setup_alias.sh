#!/usr/bin/env bash
set -u

ALIAS="${XMU_BCI_ALIAS:-xmu-bci}"
DEFAULT_HOST="10.26.42.164"
DEFAULT_USER="jovyan"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${HOME:?}/.ssh/config"

usage() {
  cat <<'EOF'
用法:
  setup_alias.sh --check
  setup_alias.sh --print --port <你的端口> [选项]
  setup_alias.sh --write --port <你的端口> [选项]

选项:
  --check              只检查实际生效的 SSH 配置
  --print              打印 Host 块（不写文件时的默认行为）
  --write              追加写入 ~/.ssh/config
  --port <端口>        从 Hub 环境查到的个人 SSH 端口
  --host <主机>        默认 10.26.42.164
  --user <用户>        默认 jovyan
  --identity <路径>    默认 ~/.ssh/id_ed25519
  --no-identity        不写 IdentityFile
  -h, --help           显示帮助

脚本会备份配置，并拒绝追加重复的 Host 块。
端口每个人不同，必须从运行中的 Hub 环境里查，不要猜。
EOF
}

die() {
  printf 'setup_alias: %s\n' "$*" >&2
  exit 1
}

has_alias_block() {
  [ -f "$CONFIG" ] || return 1
  awk -v alias="$ALIAS" '
    /^[[:space:]]*Host[[:space:]]/ {
      line = $0
      sub(/^[[:space:]]*Host[[:space:]]+/, "", line)
      n = split(line, parts, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        if (parts[i] == alias) found = 1
      }
    }
    END { exit found ? 0 : 1 }
  ' "$CONFIG"
}

render_block() {
  local port="$1" host="$2" user="$3" identity="$4"
  printf 'Host %s\n' "$ALIAS"
  printf '  HostName %s\n' "$host"
  printf '  User %s\n' "$user"
  printf '  Port %s\n' "$port"
  if [ -n "$identity" ]; then
    printf '  IdentityFile %s\n' "$identity"
    if [ -f "$identity" ]; then
      printf '  IdentitiesOnly yes\n'
    else
      printf '  # 注意: %s 还不存在；生成密钥或修改这一行。\n' "$identity"
    fi
  fi
  printf '  ServerAliveInterval 60\n'
  printf '  ServerAliveCountMax 3\n'
}

check_effective() {
  if [ -x "$SCRIPT_DIR/bci.sh" ]; then
    "$SCRIPT_DIR/bci.sh" check
  else
    bash "$SCRIPT_DIR/bci.sh" check
  fi
}

mode="print"
write=0
port=""
host="$DEFAULT_HOST"
user="$DEFAULT_USER"
identity="$HOME/.ssh/id_ed25519"

while [ $# -gt 0 ]; do
  case "$1" in
    --check) mode="check" ;;
    --print) mode="print" ;;
    --write) write=1; mode="print" ;;
    --port)
      [ $# -ge 2 ] || die "--port 需要一个值"
      port="$2"; shift
      ;;
    --host)
      [ $# -ge 2 ] || die "--host 需要一个值"
      host="$2"; shift
      ;;
    --user)
      [ $# -ge 2 ] || die "--user 需要一个值"
      user="$2"; shift
      ;;
    --identity)
      [ $# -ge 2 ] || die "--identity 需要一个值"
      identity="$2"; shift
      ;;
    --no-identity) identity="" ;;
    -h|--help) usage; exit 0 ;;
    *) die "不认识的参数: $1" ;;
  esac
  shift
done

if [ "$mode" = "check" ]; then
  check_effective
  exit $?
fi

if [ -n "$port" ]; then
  case "$port" in
    ''|*[!0-9]*) die "端口必须是数字: $port" ;;
  esac
  if [ "$port" -lt 1 ] || [ "$port" -gt 65535 ]; then
    die "端口必须在 1-65535 之间: $port"
  fi
  if [ "$port" -eq 22 ]; then
    die "22 不是 164 的 SSH 端口；请用 Hub 环境里查到的个人端口"
  fi
fi

if [ "$write" -eq 0 ]; then
  if [ -z "$port" ]; then
    printf '# 把 <你的端口> 换成 Hub 环境里查到的个人端口。\n'
    render_block "<你的端口>" "$host" "$user" "$identity"
  else
    render_block "$port" "$host" "$user" "$identity"
  fi
  exit 0
fi

[ -n "$port" ] || die "--write 需要 --port <你的端口>；请在 Hub 环境里查"

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

if check_effective >/dev/null 2>&1; then
  printf '别名 %s 已经配置正常，未做修改。\n' "$ALIAS"
  exit 0
fi

if has_alias_block; then
  die "~/.ssh/config 里已经有 Host $ALIAS；请编辑已有块，不要追加重复项。"
fi

if [ -f "$CONFIG" ]; then
  backup="$CONFIG.bak.$(date +%Y%m%d-%H%M%S)"
  cp -p "$CONFIG" "$backup"
  printf '备份: %s\n' "$backup"
  if [ -s "$CONFIG" ] && [ -n "$(tail -c 1 "$CONFIG")" ]; then
    printf '\n' >> "$CONFIG"
  fi
else
  : > "$CONFIG"
fi

{
  printf '# 由 xmu-bci setup 添加于 %s\n' "$(date +%F)"
  render_block "$port" "$host" "$user" "$identity"
} >> "$CONFIG"

chmod 600 "$CONFIG"
printf '已写入 Host %s 到 %s\n' "$ALIAS" "$CONFIG"
printf '\n实际生效配置:\n'
if ! check_effective; then
  printf '警告: 实际生效配置仍不匹配，检查 Include 文件或已有 Host 块。\n' >&2
  exit 1
fi

