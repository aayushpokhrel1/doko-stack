# Installs the safe core of every tool in tools.txt (Windows PowerShell 5.1 or 7).
#
#   ./install.ps1 [-Dir DIR]
#
# DIR is where the tools live, default: tools/ inside this repo (gitignored), so one folder holds
# the whole stack and deleting it removes the lot. Each tool is found there
# by its git remote (or cloned), pulled, and installed by ITS OWN installer: nothing here copies a
# tool's code or install logic. Nothing here makes a system change either (no elevation, sshd,
# Tailscale, WSL); those stay in each tool's full setup, which the summary names.
#
# $ErrorActionPreference is deliberately NOT 'Stop': one tool failing must never stop the others.
param([string] $Dir = (Join-Path $PSScriptRoot 'tools'))

$Root = $PSScriptRoot

# Tells a tool's own installer it runs under this one, so it can skip steps this script does
# next (delegation-pipeline's "now install the plugin" lines).
$env:DOKO_STACK = '1'

# Every tool's output goes through `| Out-Host`, and PowerShell 5.1 decodes a native command's
# piped output with the console's OEM code page, so the claude CLI's UTF-8 ellipsis and tick
# arrived as three-character garbage. Decode as UTF-8 for this run, and put the console back before
# exiting. The try: a host with no console (some CI runners) throws on the setter, and then nothing
# needs fixing. (Keep this file ASCII: 5.1 reads a BOM-less script as ANSI.)
$savedEncoding = [Console]::OutputEncoding
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
if (-not $Dir) { $Dir = Join-Path $Root 'tools' }
$ToolsFile = if ($env:CCS_TOOLS_FILE) { $env:CCS_TOOLS_FILE } else { Join-Path $Root 'tools.txt' }

function Have-Command([string] $Name) {
  return [bool] (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Write-Warn([string] $Message) { Write-Host " warning: $Message" }

# Remotes are compared as lowercase "owner/repo", because the same repo is spelled several ways:
# https or SSH (git@github.com:owner/repo), with or without .git or a trailing /, any case.
function Get-NormUrl([string] $Url) {
  $u = (($Url.Trim().ToLowerInvariant() -replace '/+$', '') -replace '\.git$', '') -replace ':', '/'
  $parts = $u -split '/'
  if ($parts.Count -lt 2) { return $u }
  # The tools moved from aayushpokhrel1 to enamelvault on 2026-12-16; checkouts cloned before then
  # keep the old owner in their remote, so both owners compare equal or they would be cloned twice.
  $owner = if ($parts[-2] -eq 'aayushpokhrel1') { 'enamelvault' } else { $parts[-2] }
  return $owner + '/' + $parts[-1]
}

# Print the checkout in $Dir whose origin is $Url. Matched by remote, not folder name: local folder
# names differ from repo names ("Delegation Pipeline"), and cloning by name would duplicate them.
function Find-Checkout([string] $Dir, [string] $Url) {
  $want = Get-NormUrl $Url
  foreach ($folder in (Get-ChildItem -LiteralPath $Dir -Directory -Force -ErrorAction SilentlyContinue)) {
    if (-not (Test-Path -LiteralPath (Join-Path $folder.FullName '.git'))) { continue }
    # 2>$null: a local-only repo with no origin would otherwise print an error per folder.
    $got = & git -C $folder.FullName remote get-url origin 2>$null
    if ($LASTEXITCODE -ne 0) { continue }
    if ((Get-NormUrl ([string] $got)) -eq $want) { return $folder.FullName }
  }
  return $null
}

# Each Install-* function THROWS on failure and returns nothing. The caller pipes it to Out-Host:
# a function that returned a bool would also return every line its commands print, and
# [bool]@('some output', $false) is $true, so a failure would read as success.

# Run a tool's own .ps1 installer. $LASTEXITCODE is reset first because a script that never calls
# `exit` leaves whatever the last native command set, possibly from an earlier tool.
function Invoke-ToolScript([string] $Script) {
  $global:LASTEXITCODE = 0
  & $Script
  if ($LASTEXITCODE -ne 0) { throw "$Script exited with $LASTEXITCODE" }
}

# A plugin that fails to install is a warning, not a failed tool: the tool's own install worked.
function Install-Plugin([string] $Marketplace, [string] $Plugin) {
  if (-not (Have-Command 'claude')) {
    Write-Host "    claude not on PATH; skipped the plugin. Later: claude plugin marketplace add $Marketplace; claude plugin install $Plugin"
    return
  }
  # Add only when missing: re-adding a registered marketplace fails, and when settings.json
  # registers it from a local folder (a dev checkout) the GitHub add is refused outright.
  # The marketplace name is the repo part of owner/repo.
  $name = $Marketplace.Split('/')[-1]
  $known = & claude plugin marketplace list --json 2>$null | Out-String
  if ($known -notmatch ('"name":\s*"' + [regex]::Escape($name) + '"')) {
    & claude plugin marketplace add $Marketplace
    if ($LASTEXITCODE -ne 0) { Write-Warn "marketplace $Marketplace did not add; run: claude plugin marketplace add $Marketplace" }
  }
  & claude plugin install $Plugin
  if ($LASTEXITCODE -ne 0) { Write-Warn "plugin $Plugin did not install; run: claude plugin install $Plugin" }
}

function Install-DelegationPipeline([string] $Path) {
  Invoke-ToolScript (Join-Path $Path 'install.ps1')
  Install-Plugin 'enamelvault/delegation-pipeline' 'delegation-pipeline'
}

# Dot-sourced inside the function: the file defines its own helpers, which must not leak into the
# next tool's install.
function Install-KnowledgePipeline([string] $Path) {
  . (Join-Path $Path 'scripts\install-scaffold.ps1')
  $scaffold = @{
    RepoDir    = $Path
    ClaudeDir  = (Join-Path $env:USERPROFILE '.claude')
    NoWslProbe = $true
  }
  if ($env:KP_VAULT) { $scaffold['Vault'] = $env:KP_VAULT }
  Install-ProjectScaffold @scaffold
}

function Install-DesignPipeline([string] $Path) {
  Invoke-ToolScript (Join-Path $Path 'scripts\install.ps1')
}

function Install-Wipboard([string] $Path) {
  if (Have-Command 'uv') {
    & uv tool install wipboard
    if ($LASTEXITCODE -ne 0) {
      & uv tool upgrade wipboard
      if ($LASTEXITCODE -ne 0) { throw 'uv could not install wipboard' }
    }
  } elseif (Have-Command 'pipx') {
    & pipx install wipboard
    if ($LASTEXITCODE -ne 0) { throw 'pipx could not install wipboard' }
  } else {
    # python, never python3: on Windows python3 is often the Store stub.
    & python -m pip install --user wipboard
    if ($LASTEXITCODE -ne 0) { throw 'pip could not install wipboard' }
  }
  Install-Plugin 'enamelvault/wipboard' 'wipboard@wipboard'
}

# Clone only. Its setup installs sshd and Tailscale and needs an elevated shell, so it is named in
# the summary, not run.
function Install-ContinuationPipeline([string] $Path) { }

function Get-FullSetup([string] $Name, [string] $Path) {
  switch ($Name) {
    'delegation-pipeline' {
      '    a DeepSeek key for the default backend (setx DEEPSEEK_API_KEY ... or ~/.claude/delegate.config.json);'
      '    OmniRoute (npx omniroute) only if you opt into the free backend'
    }
    'knowledge-pipeline' {
      "    Graphify, claude-obsidian and the vault: & `"$Path\setup.ps1`" (needs WSL with metadata on the mount),"
      '    then Obsidian: https://obsidian.md'
    }
    'design-pipeline' { '    nothing if its dependency check above said ok on every line; each MISSING line names where to get that skill' }
    'wipboard' {
      "    register your folder of repos: wipboard init `"$Dir`". The phone Worker is optional"
    }
    'continuation-pipeline' {
      "    Tailscale on this machine and your phone, then $Path\setup.ps1 from an elevated PowerShell."
      '    The app-path bridge is optional'
    }
  }
}

# kebab-case to PascalCase: delegation-pipeline -> DelegationPipeline.
function Get-InstallFunctionName([string] $Name) {
  $pascal = ($Name -split '-' | ForEach-Object {
    if ($_) { $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1) }
  }) -join ''
  return "Install-$pascal"
}

if (-not (Test-Path -LiteralPath $Dir)) { New-Item -ItemType Directory -Force -Path $Dir | Out-Null }
if (-not (Test-Path -LiteralPath $Dir)) { exit 1 }

$results = New-Object System.Collections.ArrayList
$failed = 0
foreach ($line in (Get-Content -LiteralPath $ToolsFile)) {
  $trimmed = $line.Trim()
  if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }
  $parts = $trimmed -split '\s+', 2
  $name = $parts[0]
  $url = if ($parts.Count -gt 1) { $parts[1].Trim() } else { '' }
  Write-Host "`n=== $name"

  $fn = Get-InstallFunctionName $name
  $path = $null
  $ok = $false
  if (-not (Get-Command $fn -ErrorAction SilentlyContinue)) {
    Write-Warn "no installer for $name in install.ps1"
  } else {
    try {
      $path = Find-Checkout $Dir $url
      if ($path) {
        Write-Host "    found $path, pulling"
        & git -C $path pull --ff-only -q
        if ($LASTEXITCODE -ne 0) { Write-Warn "pull failed; installing $path as it is" }
      } else {
        $path = Join-Path $Dir $name
        Write-Host "    cloning into $path"
        & git clone -q $url $path
        if ($LASTEXITCODE -ne 0) { $path = $null }
      }
    } catch {
      Write-Warn "$name failed: $($_.Exception.Message)"
      $path = $null
    }
    # Outside the try: a tool's installer that throws is caught here, and one tool's failure never
    # stops the next.
    if ($path) {
      try { & $fn $path | Out-Host; $ok = $true } catch { Write-Warn "$name failed: $($_.Exception.Message)"; $ok = $false }
    }
  }

  if ($ok) {
    [void] $results.Add([pscustomobject]@{ Ok = $true; Name = $name; Path = $path })
  } else {
    $failed = 1
    # A failed clone leaves no checkout, so the summary names the tool without a path.
    [void] $results.Add([pscustomobject]@{ Ok = $false; Name = $name; Path = $path })
  }
}

Write-Host "`n=== Summary"
foreach ($r in $results) {
  if ($r.Ok) { Write-Host "ok      $($r.Name)" } else { Write-Host "FAILED  $($r.Name)" }
  if ($r.Path) {
    Write-Host '  Full setup still needs:'
    Get-FullSetup $r.Name $r.Path
  }
}

try { [Console]::OutputEncoding = $savedEncoding } catch { }
# Run as ./install.ps1 the script shares the caller's process, so the marker would outlive it.
Remove-Item Env:\DOKO_STACK -ErrorAction SilentlyContinue
exit $failed
