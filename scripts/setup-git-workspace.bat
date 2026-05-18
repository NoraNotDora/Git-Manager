@echo off
setlocal EnableExtensions EnableDelayedExpansion

set "SCRIPT_DIR=%~dp0"
for %%I in ("%SCRIPT_DIR%..") do set "SKILL_DIR=%%~fI"
set "ENV_FILE=%SKILL_DIR%\.env"
set "CLI_TARGET_DIR="
set "DRY_RUN=false"

:parse_args
if "%~1"=="" goto args_done
if "%~1"=="--env" (
  if "%~2"=="" goto usage
  set "ENV_FILE=%~2"
  shift
  shift
  goto parse_args
)
if "%~1"=="--target" (
  if "%~2"=="" goto usage
  set "CLI_TARGET_DIR=%~2"
  shift
  shift
  goto parse_args
)
if "%~1"=="--dry-run" (
  set "DRY_RUN=true"
  shift
  goto parse_args
)
if "%~1"=="-h" goto usage
if "%~1"=="--help" goto usage
echo error: unknown argument: %~1 1>&2
exit /b 1

:usage
echo Usage: setup-git-workspace.bat [--env FILE] [--target DIR] [--dry-run]
exit /b 1

:args_done
if exist "%ENV_FILE%" call :load_env "%ENV_FILE%"

where git >nul 2>nul
if errorlevel 1 (
  echo error: git is required 1>&2
  exit /b 1
)

if not defined GWM_MODE set "GWM_MODE=simple"
if defined CLI_TARGET_DIR (
  set "TARGET_DIR=%CLI_TARGET_DIR%"
) else if defined GWM_TARGET_DIR (
  set "TARGET_DIR=%GWM_TARGET_DIR%"
) else (
  set "TARGET_DIR=%CD%"
)
if not defined GWM_INIT_REPO set "GWM_INIT_REPO=false"
if not defined GWM_CREATE_TARGET_DIR set "GWM_CREATE_TARGET_DIR=false"
if not defined GWM_IDENTITY_ALIAS set "GWM_IDENTITY_ALIAS=default"
if not defined GWM_DEFAULT_BRANCH set "GWM_DEFAULT_BRANCH=main"
if not defined GWM_FETCH_PRUNE set "GWM_FETCH_PRUNE=true"
if not defined GWM_PULL_FF set "GWM_PULL_FF=only"
if not defined GWM_PUSH_AUTO_SETUP_REMOTE set "GWM_PUSH_AUTO_SETUP_REMOTE=true"
if not defined GWM_USER_USE_CONFIG_ONLY set "GWM_USER_USE_CONFIG_ONLY=true"
if not defined GWM_REMOTE_NAME set "GWM_REMOTE_NAME=origin"
if not defined GWM_OVERWRITE_REMOTE set "GWM_OVERWRITE_REMOTE=false"
if not defined GWM_AUTH_MODE set "GWM_AUTH_MODE=https"
if not defined GWM_CREATE_SSH_KEY set "GWM_CREATE_SSH_KEY=false"

if not defined GWM_GIT_USER_NAME (
  echo error: GWM_GIT_USER_NAME is required 1>&2
  exit /b 1
)
if not defined GWM_GIT_USER_EMAIL (
  echo error: GWM_GIT_USER_EMAIL is required 1>&2
  exit /b 1
)

for %%I in ("%TARGET_DIR%") do set "TARGET_DIR=%%~fI"

if not exist "%TARGET_DIR%" (
  if /I "%GWM_CREATE_TARGET_DIR%"=="true" (
    call :run mkdir "%TARGET_DIR%"
  ) else (
    echo error: target directory does not exist: %TARGET_DIR% 1>&2
    exit /b 1
  )
)

if /I not "%GWM_MODE%"=="simple" if /I not "%GWM_MODE%"=="multi-identity" if /I not "%GWM_MODE%"=="shared-server" (
  echo error: GWM_MODE must be simple, multi-identity, or shared-server 1>&2
  exit /b 1
)

if /I not "%GWM_AUTH_MODE%"=="https" if /I not "%GWM_AUTH_MODE%"=="ssh" (
  echo error: GWM_AUTH_MODE must be https or ssh 1>&2
  exit /b 1
)

git -C "%TARGET_DIR%" rev-parse --is-inside-work-tree >nul 2>nul
if errorlevel 1 (
  if /I "%GWM_INIT_REPO%"=="true" (
    call :run git -C "%TARGET_DIR%" init -b "%GWM_DEFAULT_BRANCH%"
    if errorlevel 1 (
      call :run git -C "%TARGET_DIR%" init
      call :run git -C "%TARGET_DIR%" symbolic-ref HEAD "refs/heads/%GWM_DEFAULT_BRANCH%"
    )
  ) else (
    echo error: target is not a Git repository; set GWM_INIT_REPO=true to initialize it 1>&2
    exit /b 1
  )
)

for /f "usebackq delims=" %%I in (`git -C "%TARGET_DIR%" rev-parse --show-toplevel`) do set "REPO_DIR=%%I"

call :run git -C "%REPO_DIR%" config --local user.name "%GWM_GIT_USER_NAME%"
call :run git -C "%REPO_DIR%" config --local user.email "%GWM_GIT_USER_EMAIL%"
call :run git -C "%REPO_DIR%" config --local user.useConfigOnly "%GWM_USER_USE_CONFIG_ONLY%"
call :run git -C "%REPO_DIR%" config --local init.defaultBranch "%GWM_DEFAULT_BRANCH%"
call :run git -C "%REPO_DIR%" config --local fetch.prune "%GWM_FETCH_PRUNE%"
call :run git -C "%REPO_DIR%" config --local pull.ff "%GWM_PULL_FF%"
call :run git -C "%REPO_DIR%" config --local push.autoSetupRemote "%GWM_PUSH_AUTO_SETUP_REMOTE%"

if defined GWM_WORKSPACE_ROOT (
  set "WORKSPACE_ROOT=%GWM_WORKSPACE_ROOT%"
) else (
  set "WORKSPACE_ROOT=%REPO_DIR%"
)
for %%I in ("%WORKSPACE_ROOT%") do set "WORKSPACE_ROOT=%%~fI"

if defined GWM_WORKSPACE_SCOPE (
  set "WORKSPACE_SCOPE=%GWM_WORKSPACE_SCOPE%"
) else (
  set "WORKSPACE_SCOPE=%REPO_DIR%"
)
for %%I in ("%WORKSPACE_SCOPE%") do set "WORKSPACE_SCOPE=%%~fI"

if defined GWM_WORKSPACE_CONFIG (
  set "WORKSPACE_CONFIG=%GWM_WORKSPACE_CONFIG%"
) else (
  set "WORKSPACE_CONFIG=%WORKSPACE_ROOT%\.gitconfig"
)
if defined GWM_IDENTITY_FILE (
  set "IDENTITY_FILE=%GWM_IDENTITY_FILE%"
) else (
  set "IDENTITY_FILE=%WORKSPACE_ROOT%\.gitconfig.identities\%GWM_IDENTITY_ALIAS%"
)
if defined GWM_SSH_CONFIG_PATH (
  set "SSH_CONFIG_PATH=%GWM_SSH_CONFIG_PATH%"
) else (
  set "SSH_CONFIG_PATH=%WORKSPACE_ROOT%\.ssh\config"
)
if defined GWM_SSH_KEY_PATH (
  set "SSH_KEY_PATH=%GWM_SSH_KEY_PATH%"
) else (
  set "SSH_KEY_PATH=%WORKSPACE_ROOT%\.ssh\id_ed25519_%GWM_IDENTITY_ALIAS%"
)
if defined GWM_SSH_HOST_ALIAS (
  set "SSH_HOST_ALIAS=%GWM_SSH_HOST_ALIAS%"
) else (
  set "SSH_HOST_ALIAS=github-%GWM_IDENTITY_ALIAS%"
)

if /I "%GWM_MODE%"=="multi-identity" call :write_workspace_config
if /I "%GWM_MODE%"=="shared-server" call :write_workspace_config

if /I "%GWM_AUTH_MODE%"=="ssh" call :write_ssh_config

if defined GWM_REMOTE_URL (
  git -C "%REPO_DIR%" remote get-url "%GWM_REMOTE_NAME%" >nul 2>nul
  if errorlevel 1 (
    call :run git -C "%REPO_DIR%" remote add "%GWM_REMOTE_NAME%" "%GWM_REMOTE_URL%"
  ) else (
    if /I "%GWM_OVERWRITE_REMOTE%"=="true" (
      call :run git -C "%REPO_DIR%" remote set-url "%GWM_REMOTE_NAME%" "%GWM_REMOTE_URL%"
    ) else (
      echo warning: remote '%GWM_REMOTE_NAME%' exists; set GWM_OVERWRITE_REMOTE=true to update it 1>&2
    )
  )
)

echo.
echo Configured Git workspace
echo   system: Windows
echo   mode: %GWM_MODE%
echo   repo: %REPO_DIR%
echo   author: %GWM_GIT_USER_NAME% ^<%GWM_GIT_USER_EMAIL%^>
if /I "%GWM_MODE%"=="multi-identity" echo   workspace config: %WORKSPACE_CONFIG%
if /I "%GWM_MODE%"=="shared-server" echo   workspace config: %WORKSPACE_CONFIG%
if /I "%GWM_AUTH_MODE%"=="ssh" echo   ssh config: %SSH_CONFIG_PATH%
if /I "%GWM_AUTH_MODE%"=="ssh" echo   ssh alias: %SSH_HOST_ALIAS%

if /I "%GWM_MODE%"=="shared-server" (
  echo.
  echo Activation for this workspace:
  echo   set "GIT_CONFIG_GLOBAL=%WORKSPACE_CONFIG%"
  if /I "%GWM_AUTH_MODE%"=="ssh" echo   set "GIT_SSH_COMMAND=ssh -F %SSH_CONFIG_PATH%"
)

echo.
echo Repo-local config:
git -C "%REPO_DIR%" config --local --show-origin --get-regexp "^(user\.|core\.sshcommand|init\.|fetch\.|pull\.|push\.)"
exit /b 0

:load_env
for /f "usebackq eol=# tokens=1* delims==" %%A in ("%~1") do (
  set "env_key=%%A"
  set "env_value=%%B"
  call :trim_var env_key
  call :trim_var env_value
  if defined env_key (
    if "!env_value:~0,1!"=="^"" if "!env_value:~-1!"=="^"" set "env_value=!env_value:~1,-1!"
    set "!env_key!=!env_value!"
  )
)
exit /b 0

:trim_var
setlocal EnableDelayedExpansion
set "s=!%~1!"
:trim_left
if defined s if "!s:~0,1!"==" " set "s=!s:~1!" & goto trim_left
:trim_right
if defined s if "!s:~-1!"==" " set "s=!s:~0,-1!" & goto trim_right
endlocal & set "%~1=%s%"
exit /b 0

:run
if /I "%DRY_RUN%"=="true" (
  echo + %*
  exit /b 0
)
%*
exit /b %ERRORLEVEL%

:write_workspace_config
for %%I in ("%IDENTITY_FILE%") do if not exist "%%~dpI" call :run mkdir "%%~dpI"
if /I "%DRY_RUN%"=="true" (
  echo + write identity file "%IDENTITY_FILE%"
) else (
  > "%IDENTITY_FILE%" echo [user]
  >> "%IDENTITY_FILE%" echo     name = %GWM_GIT_USER_NAME%
  >> "%IDENTITY_FILE%" echo     email = %GWM_GIT_USER_EMAIL%
)

set "WORKSPACE_SCOPE_GIT=%WORKSPACE_SCOPE:\=/%"
if not "%WORKSPACE_SCOPE_GIT:~-1%"=="/" set "WORKSPACE_SCOPE_GIT=%WORKSPACE_SCOPE_GIT%/"
set "IDENTITY_FILE_GIT=%IDENTITY_FILE:\=/%"

call :run git config --file "%WORKSPACE_CONFIG%" user.useConfigOnly "%GWM_USER_USE_CONFIG_ONLY%"
call :run git config --file "%WORKSPACE_CONFIG%" init.defaultBranch "%GWM_DEFAULT_BRANCH%"
call :run git config --file "%WORKSPACE_CONFIG%" fetch.prune "%GWM_FETCH_PRUNE%"
call :run git config --file "%WORKSPACE_CONFIG%" pull.ff "%GWM_PULL_FF%"
call :run git config --file "%WORKSPACE_CONFIG%" push.autoSetupRemote "%GWM_PUSH_AUTO_SETUP_REMOTE%"
call :run git config --file "%WORKSPACE_CONFIG%" "includeIf.gitdir:%WORKSPACE_SCOPE_GIT%.path" "%IDENTITY_FILE_GIT%"

if /I "%GWM_MODE%"=="shared-server" (
  call :run git config --file "%WORKSPACE_CONFIG%" core.excludesFile "%WORKSPACE_ROOT%\.gitignore_global"
  if not exist "%WORKSPACE_ROOT%\.gitignore_global" type nul > "%WORKSPACE_ROOT%\.gitignore_global"
)
exit /b 0

:write_ssh_config
for %%I in ("%SSH_CONFIG_PATH%") do if not exist "%%~dpI" call :run mkdir "%%~dpI"

if /I "%GWM_CREATE_SSH_KEY%"=="true" if not exist "%SSH_KEY_PATH%" (
  where ssh-keygen >nul 2>nul
  if errorlevel 1 (
    echo error: ssh-keygen is required for GWM_CREATE_SSH_KEY=true 1>&2
    exit /b 1
  )
  call :run ssh-keygen -t ed25519 -C "%GWM_GIT_USER_EMAIL%" -N "" -f "%SSH_KEY_PATH%"
)

if /I "%DRY_RUN%"=="true" (
  echo + write ssh alias "%SSH_HOST_ALIAS%" to "%SSH_CONFIG_PATH%"
) else (
  findstr /C:"Host %SSH_HOST_ALIAS%" "%SSH_CONFIG_PATH%" >nul 2>nul
  if errorlevel 1 (
    >> "%SSH_CONFIG_PATH%" echo Host %SSH_HOST_ALIAS%
    >> "%SSH_CONFIG_PATH%" echo     HostName github.com
    >> "%SSH_CONFIG_PATH%" echo     User git
    >> "%SSH_CONFIG_PATH%" echo     IdentityFile %SSH_KEY_PATH%
    >> "%SSH_CONFIG_PATH%" echo     IdentitiesOnly yes
  )
)

call :run git -C "%REPO_DIR%" config --local core.sshCommand "ssh -F %SSH_CONFIG_PATH%"
if /I "%GWM_MODE%"=="multi-identity" call :run git config --file "%WORKSPACE_CONFIG%" core.sshCommand "ssh -F %SSH_CONFIG_PATH%"
if /I "%GWM_MODE%"=="shared-server" call :run git config --file "%WORKSPACE_CONFIG%" core.sshCommand "ssh -F %SSH_CONFIG_PATH%"
exit /b 0
