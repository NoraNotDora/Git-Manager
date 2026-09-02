# Git Workspace Manager

Codex skill for managing Git identity and GitHub authentication on shared servers, multi-account machines, and ordinary repos with incorrect commit authors.

## Quick Start

```bash
cp .env.sample .env
$EDITOR .env
bash scripts/setup-git-workspace.sh --env .env --target /path/to/repo
```

For a temporary author/committer identity in only the current terminal:

```bash
source scripts/use-temp-identity.sh "Your Name" "you@example.com"
```

To clear it:

```bash
source scripts/use-temp-identity.sh --clear
```

If your shell workflow cannot use `source`, print shell exports and evaluate them:

```bash
eval "$(scripts/use-temp-identity.sh --print "Your Name" "you@example.com")"
```

For HTTPS pushes with a token stored in ignored `.env`:

```bash
bash scripts/push-with-env-token.sh --env .env --target /path/to/repo
```

On Windows CMD:

```bat
copy .env.sample .env
notepad .env
scripts\setup-git-workspace.bat --env .env --target C:\path\to\repo
```

On Windows PowerShell, use the native token push helper:

```powershell
copy .env.sample .env
notepad .env
powershell -ExecutionPolicy Bypass -File .\scripts\push-with-env-token.ps1 -EnvFile .env -Target C:\path\to\repo
```

If `GITHUB_TOKEN` is empty, the script stops immediately and asks you to fill it instead of letting `git push` hang on an invisible credential prompt.
If system Git points to a stale proxy, pass the current proxy explicitly:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\push-with-env-token.ps1 -EnvFile .env -Target C:\path\to\repo -HttpProxy http://127.0.0.1:7890 -HttpsProxy http://127.0.0.1:7890
```

Default mode is `simple`, which only configures the target repository. Use `multi-identity` for `includeIf` author switching, and `shared-server` for isolated workspace `.gitconfig` / `.ssh/config`.

## Files

- `SKILL.md`: concise runtime instructions for future agents.
- `.env.sample`: supported configuration variables.
- `scripts/setup-git-workspace.sh`: Unix/macOS/Linux/Git Bash setup.
- `scripts/use-temp-identity.sh`: current-terminal temporary Git author/committer identity.
- `scripts/push-with-env-token.sh`: one-shot HTTPS push using `GITHUB_TOKEN` from ignored `.env`.
- `scripts/setup-git-workspace.bat`: Windows CMD setup.
- `scripts/push-with-env-token.ps1`: Windows PowerShell HTTPS push using `GITHUB_TOKEN` from ignored `.env`.

## Publishing Notes

Before publishing on GitHub, choose and add a `LICENSE`, then initialize a real Git repository if this packaged skill directory does not already contain one.
