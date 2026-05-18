# Git Workspace Manager

Codex skill for managing Git identity and GitHub authentication on shared servers, multi-account machines, and ordinary repos with incorrect commit authors.

## Quick Start

```bash
cp .env.sample .env
$EDITOR .env
bash scripts/setup-git-workspace.sh --env .env --target /path/to/repo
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

Default mode is `simple`, which only configures the target repository. Use `multi-identity` for `includeIf` author switching, and `shared-server` for isolated workspace `.gitconfig` / `.ssh/config`.

## Files

- `SKILL.md`: concise runtime instructions for future agents.
- `.env.sample`: supported configuration variables.
- `scripts/setup-git-workspace.sh`: Unix/macOS/Linux/Git Bash setup.
- `scripts/push-with-env-token.sh`: one-shot HTTPS push using `GITHUB_TOKEN` from ignored `.env`.
- `scripts/setup-git-workspace.bat`: Windows CMD setup.
- `SKILL-v2.md`: historical draft kept for comparison.

## Publishing Notes

Before publishing on GitHub, choose and add a `LICENSE`, then initialize a real Git repository if this packaged skill directory does not already contain one.
