---
name: git-workspace-manager
description: 在共享服务器、多 GitHub 身份、多人共用机器、按目录切换 Git 身份、修复错误 author、配置 GitHub 认证/SSH key、私有仓库 bootstrap、includeIf、Permission denied(publickey) 或希望长期管理 Git 配置时使用。默认先用仓库内脚本和 repo-local 配置，只有明确需要时再升级到多身份或 shared-server 隔离。
compatibility:
  tools: terminal, git
  optional_tools: gh, ssh-keygen
---

# Git Workspace Manager

目标：用最少上下文完成 Git identity/auth 配置，并避免污染共享机器的全局环境。

## First Move

1. 先审计，不直接写共享 `~/.gitconfig` 或 `~/.ssh/config`。
2. 若可访问本 skill 目录，优先使用脚本，不手写重复配置：
   - Unix/macOS/Linux/Git Bash: `bash scripts/setup-git-workspace.sh --env .env --target <repo>`
   - 当前终端临时 identity: `source scripts/use-temp-identity.sh "Your Name" "you@example.com"`
   - HTTPS token push: `bash scripts/push-with-env-token.sh --env .env --target <repo>`
   - Windows CMD: `scripts\setup-git-workspace.bat --env .env --target <repo>`
   - Windows PowerShell token push: `powershell -ExecutionPolicy Bypass -File .\scripts\push-with-env-token.ps1 -EnvFile .env -Target <repo>`
3. 让用户或你复制 `.env.sample` 为 `.env`，只填需要的变量。不要提交 `.env`。

## Mode Selection

- `simple` 默认：单账号、修 author、普通 push/pull。只设置当前 repo 的 `user.name`、`user.email`、常用 Git 默认项；认证优先 `gh auth login` / HTTPS token。
- `multi-identity`：用户明确要不同目录自动切换 author。使用 `includeIf` 和 identity 文件；认证仍可继续用 HTTPS。
- `shared-server`：多人服务器、GPU 服务器、共享 HOME、SSH key 冲突、不想污染全局配置。使用 workspace-scoped `.gitconfig` / `.ssh/config`，通过环境变量激活。

不要把 commit author、GitHub 登录、SSH key、`includeIf` 混成一个问题。`includeIf` 主要解决 author identity；GitHub auth 另行处理。

## Script Contract

脚本读取 `.env` 或 `--env <file>`，默认作用于当前目录或 `--target <repo>`。

最少必填：

```env
GWM_GIT_USER_NAME="Your Name"
GWM_GIT_USER_EMAIL="you@example.com"
```

常用可选：

```env
GWM_MODE=simple
GWM_AUTH_MODE=https
GWM_PUSH_USERNAME=
GWM_HTTP_PROXY=
GWM_HTTPS_PROXY=
GWM_REMOTE_URL=
GWM_OVERWRITE_REMOTE=false
```

多身份/shared-server 时再填：

```env
GWM_IDENTITY_ALIAS=work
GWM_WORKSPACE_ROOT=/path/to/workspace
GWM_WORKSPACE_SCOPE=/path/to/workspace/repos
GWM_AUTH_MODE=ssh
GWM_CREATE_SSH_KEY=false
```

## What Scripts Do

所有模式都会在目标 repo 内设置：

- `user.name` / `user.email`
- `user.useConfigOnly`
- `init.defaultBranch`
- `fetch.prune`
- `pull.ff`
- `push.autoSetupRemote`
- 可选 remote URL

`multi-identity` 和 `shared-server` 还会创建：

- `<workspace>/.gitconfig`
- `<workspace>/.gitconfig.identities/<alias>`
- `includeIf "gitdir:<scope>/"` 规则

`GWM_AUTH_MODE=ssh` 时会创建或复用：

- `<workspace>/.ssh/config`
- `Host github-<alias>` SSH alias
- 可选独立 key：`GWM_CREATE_SSH_KEY=true`
- repo-local `core.sshCommand`

## Manual Fallback

只有脚本不可用时才手动做同等操作。

Simple repo author:

```bash
git -C <repo> config --local user.name "Your Name"
git -C <repo> config --local user.email "you@example.com"
git -C <repo> config --local user.useConfigOnly true
```

HTTPS auth 默认优先：

```bash
gh auth login
git -C <repo> remote set-url origin https://github.com/USER/REPO.git
```

如果 HTTPS push 报 `Permission ... denied to <wrong-user>`，这是认证凭据账号错了，不是 `user.name` 错了。不要把 token 写入 remote URL；优先重新 `gh auth login`，或用临时 helper：

```bash
bash scripts/push-with-env-token.sh --env .env --target <repo>
```

Windows PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\push-with-env-token.ps1 -EnvFile .env -Target <repo>
```

如果 `.env` 中没有 `GITHUB_TOKEN`，必须明确提醒用户填写 GitHub token，而不是继续执行会卡住的 `git push`。token 需要有目标仓库的 push 权限。
如果 Windows 的系统 Git proxy 指向过期端口，先查当前代理端口，再用 `-HttpProxy` / `-HttpsProxy` 或 `.env` 中的 `GWM_HTTP_PROXY` / `GWM_HTTPS_PROXY` 覆盖，不要直接修改全局 Git 配置。

Current-terminal temporary identity:

```bash
source scripts/use-temp-identity.sh "Your Name" "you@example.com"
```

这只设置当前 shell 的环境变量：

- `GIT_AUTHOR_NAME`
- `GIT_AUTHOR_EMAIL`
- `GIT_COMMITTER_NAME`
- `GIT_COMMITTER_EMAIL`

不会写入 `~/.gitconfig` 或 repo `.git/config`，不会影响其他终端。清理时使用：

```bash
source scripts/use-temp-identity.sh --clear
```

如果不能使用 `source`，可用：

```bash
eval "$(scripts/use-temp-identity.sh --print "Your Name" "you@example.com")"
```

SSH remote 只在需要 SSH alias 时使用：

```bash
git -C <repo> remote set-url origin git@github-<alias>:USER/REPO.git
```

Shared-server 激活方式：

```bash
export GIT_CONFIG_GLOBAL=/path/to/workspace/.gitconfig
export GIT_SSH_COMMAND="ssh -F /path/to/workspace/.ssh/config"
```

## Audit Checklist

写入前后至少检查：

```bash
git -C <repo> config --show-origin --get-regexp '^(user\.|core\.sshcommand|init\.|fetch\.|pull\.|push\.)'
git -C <repo> remote -v
git -C <repo> status --short
```

如果使用 workspace config：

```bash
git config --file /path/to/workspace/.gitconfig --get-regexp '.*'
```

如果使用 SSH alias：

```bash
ssh -F /path/to/workspace/.ssh/config -G github-<alias>
```

## Safety Rules

- 默认不修改共享 `~/.gitconfig` 或 `~/.ssh/config`。
- 不覆盖已有 SSH key；需要新 key 时先检查路径。
- 不删除未知 alias、remote、identity 文件。
- 已有 remote 只在 `GWM_OVERWRITE_REMOTE=true` 时修改。
- 真实 token/key 不写入仓库；`.env` 必须被忽略。
