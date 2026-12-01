#!/usr/bin/env bash
set -u

HOST="${XMU_BCI_HOST:-xmu-bci}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=30 -o ServerAliveCountMax=4)

usage() {
  cat <<'EOF'
用法:
  bci.sh check [--test] [--accept-new]
  bci.sh status
  bci.sh run '<shell 命令>'
  bci.sh run - <<'SCRIPT' ... SCRIPT
  bci.sh put <本地> [远端]
  bci.sh get [-r] <远端> [本地]
  bci.sh job [--dir <远端目录>] <bci-job 参数...>
  bci.sh logs <作业名> [行数]
  bci.sh help

环境变量:
  XMU_BCI_HOST   SSH 别名（默认 xmu-bci）
EOF
}

die() {
  printf 'bci: %s\n' "$*" >&2
  exit 1
}

field() {
  local key="$1" data="$2"
  printf '%s\n' "$data" | awk -v k="$key" '$1 == k { print $2; exit }'
}

config_for_host() {
  ssh -G "$HOST" 2>/dev/null
}

check_alias() {
  local quiet="${1:-}"
  local data hostname user port identity

  if ! data="$(config_for_host)"; then
    printf 'bci: 无法读取 SSH 配置: %s\n' "$HOST" >&2
    return 1
  fi

  hostname="$(field hostname "$data")"
  user="$(field user "$data")"
  port="$(field port "$data")"
  identity="$(field identityfile "$data")"

  if [ "$quiet" != "quiet" ]; then
    printf '别名: %s\n' "$HOST"
    printf '  主机: %s\n' "${hostname:-?}"
    printf '  用户: %s\n' "${user:-?}"
    printf '  端口: %s\n' "${port:-?}"
    printf '  身份文件: %s\n' "${identity:-<默认>}"
  fi

  case "$hostname" in
    10.26.42.164|xmu-bci-jupyter.duckdns.org) ;;
    *)
      printf 'bci: 别名 %s 没有指向 164 服务器（HostName=%s, Port=%s）。\n' "$HOST" "${hostname:-?}" "${port:-?}" >&2
      printf 'bci: 创建方式: bash scripts/setup_alias.sh --write --port <你的端口>\n' >&2
      printf 'bci: 端口请在运行中的 Hub 环境里查；见 references/first-time-setup.md。\n' >&2
      return 1
      ;;
  esac

  case "$port" in
    ''|*[!0-9]*)
      printf 'bci: 别名 %s 的端口无效: %s\n' "$HOST" "${port:-<空>}" >&2
      return 1
      ;;
  esac

  if [ "$port" -eq 22 ]; then
    printf 'bci: 别名 %s 用的是 22 端口；164 服务器需要用户自己的 SSH 端口。\n' "$HOST" >&2
    printf 'bci: 创建方式: bash scripts/setup_alias.sh --write --port <你的端口>\n' >&2
    return 1
  fi

  if [ "$user" != "jovyan" ]; then
    printf 'bci: 别名 %s 的用户是 %s；164 服务器要求 jovyan。\n' "$HOST" "${user:-?}" >&2
    return 1
  fi

  if [ "$quiet" != "quiet" ]; then
    printf '别名配置正常。\n'
  fi
  return 0
}

explain_error() {
  local msg="$1"
  case "$msg" in
    *"Connection closed"*|*"kex_exchange_identification"*)
      printf '提示: TCP 已到主机，但 SSH 没准备好。Hub 环境可能没启动或还在启动；如果已启动，请核对端口。\n' >&2
      ;;
    *"Connection refused"*)
      printf '提示: Hub 环境可能已停止。打开 https://xmu-bci-jupyter.duckdns.org/ 启动，等 1-3 分钟。\n' >&2
      ;;
    *"Operation not permitted"*)
      printf '提示: 本地沙箱或防火墙挡了出站 SSH。换有网络权限的环境，或检查 VPN。\n' >&2
      ;;
    *"timed out"*|*"Connection timed out"*)
      printf '提示: 请连厦大 VPN，或接入校园网。\n' >&2
      ;;
    *"Permission denied (publickey)"*)
      printf '提示: 公钥没装好或权限不对。见 references/first-time-setup.md。\n' >&2
      ;;
    *"Host key verification failed"*)
      printf '提示: 环境重建过，host key 变了。删掉旧 known_hosts 记录再连。\n' >&2
      ;;
    *"Could not resolve hostname"*)
      printf '提示: DNS 或网络问题，检查 VPN。\n' >&2
      ;;
    *"port forwarding failed"*)
      printf '提示: 平台禁止端口转发。\n' >&2
      ;;
    *"Too many authentication failures"*|*"MaxAuthTries"*)
      printf '提示: 停止重试；修好公钥，或配 IdentitiesOnly yes。\n' >&2
      ;;
  esac
}

cmd_check() {
  local test=0 accept_new=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --test) test=1 ;;
      --accept-new) accept_new=1 ;;
      -h|--help) usage; return 0 ;;
      *) die "check 不认识的参数: $1" ;;
    esac
    shift
  done

  check_alias || return 1

  if [ "$test" -eq 1 ]; then
    local opts=("${SSH_OPTS[@]}")
    if [ "$accept_new" -eq 1 ]; then
      opts+=(-o StrictHostKeyChecking=accept-new)
    fi
    printf '正在测试 SSH (%s)...\n' "$HOST"
    local out rc
    out="$(ssh "${opts[@]}" "$HOST" 'printf "OK:%s@%s\n" "$(whoami)" "$(hostname)"' 2>&1)"
    rc=$?
    printf '%s\n' "$out"
    if [ "$rc" -ne 0 ]; then
      explain_error "$out"
      return 2
    fi
  fi
  return 0
}

cmd_run() {
  local cmd=""
  if [ $# -eq 0 ]; then
    die "run 需要一条命令或 -"
  fi
  if [ "$1" = "-" ]; then
    cmd="$(cat)"
  else
    cmd="$*"
  fi
  [ -n "$cmd" ] || die "命令为空"
  check_alias quiet || return 1
  printf '%s\n' "$cmd" | ssh "${SSH_OPTS[@]}" "$HOST" 'bash -ls'
}

cmd_status() {
  check_alias quiet || return 1
  ssh "${SSH_OPTS[@]}" "$HOST" 'bash -ls' <<'REMOTE'
set -u
echo "== 身份 =="
printf '主机: '; hostname
printf '用户: '; whoami
printf '时间: '; date
echo "== 路径 =="
df -h /datasets /home/jovyan 2>/dev/null || true
echo "== /datasets 顶层 =="
ls -1 /datasets 2>/dev/null || true
echo "== GPU =="
if command -v nvidia-smi >/dev/null 2>&1; then
  nvidia-smi --query-gpu=name,memory.total,memory.used,utilization.gpu --format=csv,noheader 2>/dev/null || nvidia-smi -L
else
  echo "未找到 nvidia-smi（CPU-only 环境或没有 GPU）"
fi
echo "== 作业 =="
if command -v bci-job >/dev/null 2>&1; then
  bci-job list 2>&1 || true
else
  echo "bci-job 不在 PATH；先 source ~/.profile"
fi
REMOTE
}

cmd_put() {
  local src="${1:-}" dest="${2:-/datasets/}"
  [ -n "$src" ] || die "put 需要本地路径"
  [ -e "$src" ] || die "本地路径不存在: $src"
  check_alias quiet || return 1

  local opts=(-q -o BatchMode=yes -o ConnectTimeout=8)
  if [ -d "$src" ]; then
    opts+=(-r)
  fi
  scp "${opts[@]}" "$src" "$HOST:$dest"
}

cmd_get() {
  local recursive=0
  if [ "${1:-}" = "-r" ]; then
    recursive=1
    shift
  fi
  local src="${1:-}" dest="${2:-}"
  [ -n "$src" ] || die "get 需要远端路径"
  if [ -z "$dest" ]; then
    dest="$(basename "$src")"
  fi
  check_alias quiet || return 1

  local opts=(-q -o BatchMode=yes -o ConnectTimeout=8)
  if [ "$recursive" -eq 1 ]; then
    opts+=(-r)
  fi
  scp "${opts[@]}" "$HOST:$src" "$dest"
}

cmd_job() {
  local dir=""
  if [ "${1:-}" = "--dir" ]; then
    dir="${2:-}"
    shift 2 || die "--dir 需要远端目录"
  fi
  [ $# -gt 0 ] || die "job 需要 bci-job 参数"

  local cmd="bci-job" arg
  for arg in "$@"; do
    cmd="$cmd $(printf '%q' "$arg")"
  done
  if [ -n "$dir" ]; then
    cmd="cd $(printf '%q' "$dir") && $cmd"
  fi
  cmd_run "$cmd"
}

cmd_logs() {
  local name="${1:-}" lines="${2:-80}"
  [ -n "$name" ] || die "logs 需要作业名"
  case "$lines" in
    ''|*[!0-9]*) die "行数必须是数字" ;;
  esac
  local qname
  qname="$(printf '%q' "$name")"
  cmd_run "if command -v timeout >/dev/null 2>&1; then timeout 10 bci-job logs $qname 2>&1 | tail -n $lines || true; else bci-job logs $qname 2>&1 | head -n $lines; fi"
}

case "${1:-help}" in
  check) shift; cmd_check "$@" ;;
  status) shift; cmd_status "$@" ;;
  run) shift; cmd_run "$@" ;;
  put) shift; cmd_put "$@" ;;
  get) shift; cmd_get "$@" ;;
  job) shift; cmd_job "$@" ;;
  logs) shift; cmd_logs "$@" ;;
  help|-h|--help) usage ;;
  *) die "未知命令: ${1:-}（试: bci.sh help）" ;;
esac

