# Runs the real install.ps1 against a throwaway USERPROFILE and a throwaway tools folder, then
# asserts what landed. Clones the real tool repos, so it needs the network.
#
#   ./tests/test-install.ps1
#
# The installer runs in a CHILD PowerShell: $HOME is fixed when PowerShell starts, so only a new
# process started after USERPROFILE is changed sees the sandbox.
# Not 'Stop': Windows PowerShell 5.1 turns any stderr line from a native command (uv prints its
# progress there) into a terminating error. The Check lines are the gate.
$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$Sandbox = Join-Path ([IO.Path]::GetTempPath()) ("ccs-test-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$HomeDir = Join-Path $Sandbox 'home'
$Dir = Join-Path $Sandbox 'my tools'   # a space, on purpose
$FakeBin = Join-Path $Sandbox 'fakebin'
New-Item -ItemType Directory -Force -Path $HomeDir, $Dir, $FakeBin | Out-Null

$saved = @{}
foreach ($k in 'USERPROFILE', 'HOME', 'UV_TOOL_DIR', 'UV_TOOL_BIN_DIR', 'PIPX_HOME', 'PIPX_BIN_DIR', 'PATH', 'CCS_TOOLS_FILE', 'GIT_TERMINAL_PROMPT', 'GIT_SSH_COMMAND') {
  $saved[$k] = [Environment]::GetEnvironmentVariable($k)
}
$env:USERPROFILE = $HomeDir
$env:HOME = $HomeDir
# Keep uv and pipx inside the sandbox too.
$env:UV_TOOL_DIR = Join-Path $HomeDir '.uv-tools'
$env:UV_TOOL_BIN_DIR = Join-Path $HomeDir '.local\bin'
$env:PIPX_HOME = Join-Path $HomeDir '.pipx'
$env:PIPX_BIN_DIR = Join-Path $HomeDir '.local\bin'
$env:PATH = "$FakeBin;$($env:UV_TOOL_BIN_DIR);$($env:PATH)"

# A fake `claude` that only records its arguments, so the plugin step runs without touching a
# real Claude Code install.
$log = Join-Path $Sandbox 'claude.log'
Set-Content -Path (Join-Path $FakeBin 'claude.cmd') -Value "@echo %*>> `"$log`"" -Encoding ascii

$shell = (Get-Process -Id $PID).Path   # the same PowerShell this test runs in (5.1 or 7)
$fails = 0
function Check($name, [scriptblock] $cond) {
  if (& $cond) { Write-Host "ok   $name" } else { Write-Host "FAIL $name"; $script:fails++ }
}
function Invoke-Installer($logFile) {
  & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Root 'install.ps1') -Dir $Dir *> $logFile
  return $LASTEXITCODE
}

try {
  # An existing checkout under a folder name that is not the repo name, with a remote spelled
  # differently. The installer must reuse it, not clone a second copy.
  git clone -q https://github.com/aayushpokhrel1/delegation-pipeline (Join-Path $Dir 'Delegation Pipeline')
  # SSH form, capitalised: how someone who cloned over SSH has it. Its pull fails in the sandbox (no
  # key), which must only warn.
  git -C (Join-Path $Dir 'Delegation Pipeline') remote set-url origin git@github.com:AayushPokhrel1/Delegation-Pipeline.git
  $env:GIT_SSH_COMMAND = 'ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL'

  foreach ($run in 1, 2) {
    $runLog = Join-Path $Sandbox "run$run.log"
    $code = Invoke-Installer $runLog
    Check "run $run exits 0" { if ($code -ne 0) { Get-Content $runLog -Tail 40 | Write-Host }; $code -eq 0 }
  }

  $C = Join-Path $HomeDir '.claude'
  Check 'existing checkout reused' { -not (Test-Path (Join-Path $Dir 'delegation-pipeline')) }
  Check 'delegate launcher'        { Test-Path (Join-Path $C 'bin\delegate') }
  Check 'project-scaffold skill'   { Test-Path (Join-Path $C 'skills\project-scaffold\SKILL.md') }
  Check 'vault-note.py'            { Test-Path (Join-Path $C 'bin\vault-note.py') }
  Check 'design-pipeline skill'    { Test-Path (Join-Path $C 'skills\design-pipeline\SKILL.md') }
  Check 'continuation cloned'      { Test-Path (Join-Path $Dir 'continuation-pipeline\.git') }
  # By path, not PATH lookup: a wipboard already installed on this machine must not pass this.
  Check 'wipboard runs' {
    $exe = Get-ChildItem -Path $HomeDir -Recurse -Filter 'wipboard.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $exe) { return $false }
    & $exe.FullName --help *> $null
    $LASTEXITCODE -eq 0
  }
  Check 'plugins installed' {
    $l = Get-Content $log -Raw -ErrorAction SilentlyContinue
    $l -match 'plugin install delegation-pipeline' -and $l -match 'plugin install wipboard@wipboard'
  }
  Check 'summary names full setup' { Select-String -Path (Join-Path $Sandbox 'run2.log') -Pattern 'Full setup' -Quiet }
  # delegation-pipeline skips its "install the plugin yourself" lines under CLAUDE_CODE_STACK.
  Check 'no duplicate plugin hint' { -not (Select-String -Path (Join-Path $Sandbox 'run2.log') -Pattern 'install the plugin:' -Quiet) }

  # One broken tool: reported, the rest still run, and the exit code says so.
  $tools = Join-Path $Sandbox 'tools.txt'
  "bogus https://github.com/aayushpokhrel1/does-not-exist.git`ncontinuation-pipeline https://github.com/aayushpokhrel1/continuation-pipeline.git" |
    Set-Content -Path $tools -Encoding ascii
  $env:CCS_TOOLS_FILE = $tools
  $env:GIT_TERMINAL_PROMPT = '0'
  $badLog = Join-Path $Sandbox 'bad.log'
  $code = Invoke-Installer $badLog
  Check 'a failed tool exits non-zero' { $code -ne 0 }
  Check 'the failed tool is named'     { Select-String -Path $badLog -Pattern 'FAILED\s+bogus' -Quiet }
  Check 'the others still ran'         { Select-String -Path $badLog -Pattern 'ok\s+continuation-pipeline' -Quiet }

  # No -Dir given: the tools go into tools\ inside the repo. Run from a sandbox copy of the repo so
  # this never touches the real checkout's tools\.
  $stack = Join-Path $Sandbox 'stack'
  New-Item -ItemType Directory -Force -Path $stack | Out-Null
  Copy-Item (Join-Path $Root 'install.ps1') $stack
  'continuation-pipeline https://github.com/aayushpokhrel1/continuation-pipeline.git' | Set-Content -Path (Join-Path $stack 'tools.txt') -Encoding ascii
  $env:CCS_TOOLS_FILE = $null
  & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $stack 'install.ps1') *> (Join-Path $Sandbox 'default.log')
  Check 'default Dir is tools\ in the repo' { Test-Path (Join-Path $stack 'tools\continuation-pipeline\.git') }
} finally {
  foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  # Junctions inside the sandbox point back into the cloned repos; deleting the whole tree is
  # fine because both ends are inside it.
  Remove-Item -Recurse -Force $Sandbox -ErrorAction SilentlyContinue
}

# Explicit exit 0: GitHub's pwsh/powershell wrapper exits with $LASTEXITCODE, which here is left
# at 1 by the deliberately broken installer run above, so a green test would report red.
if ($fails -eq 0) { Write-Host 'all checks passed'; exit 0 } else { Write-Host "$fails check(s) failed"; exit 1 }
