# Operations

## Run

```bash
./install.sh [DIR]          # Linux, macOS, Git Bash
./install.ps1 [-Dir DIR]    # Windows PowerShell 5.1 or 7
```

`DIR` defaults to `tools/` inside this repo (gitignored). The tool list is `tools.txt`; `CCS_TOOLS_FILE`
points both installers at another list (the tests use it to feed in a broken entry).

## Verify

```bash
python -m unittest discover -s tests -v     # the handover budget
bash tests/test-install.sh                  # the real install.sh, throwaway HOME
./tests/test-install.ps1                    # the real install.ps1, throwaway USERPROFILE
```

The two installer tests clone the real tool repos, so they need the network and take a few
minutes. They assert what landed in the sandbox, that an existing checkout under another folder
name is reused, that a second run is clean, and that a broken tool is reported with a non-zero exit
while the rest still install. A fake `claude` on PATH records the plugin commands instead of
running them.

## CI

`.github/workflows/ci.yml`: Linux runs the bash test; Windows runs the PowerShell test under
Windows PowerShell 5.1 and the bash test under Git Bash. It also runs weekly, because the tools
change without this repo changing, and a tool's installer change can break this one silently.

## Environment traps

- **PowerShell fixes `$HOME` at startup.** Changing `$env:USERPROFILE` inside a running session does
  not move `$HOME`, so the tools' installers would write to the real profile. The test runs the
  installer in a child PowerShell started after the sandbox is set.
- **uv and pipx ignore `HOME` on Windows.** The tests set `UV_TOOL_DIR`, `UV_TOOL_BIN_DIR`,
  `PIPX_HOME` and `PIPX_BIN_DIR` into the sandbox, or a test run installs wipboard into the real
  profile and a stale real install can make the check pass.
- **Folder names are not repo names.** A local checkout can be called anything ("Delegation Pipeline").
  The installers match a checkout by its `origin` remote, reduced to lowercase `owner/repo` so the
  https and SSH forms match, never by folder name.
- **The bash loop reads `tools.txt` on fd 3.** On stdin, `git`, `uv` and `claude` inside the loop
  can swallow the rest of the list.
- **On Windows, a Git Bash run copies instead of linking** the Knowledge-Pipeline files, because
  that tool's `ln -s` falls back to a copy there. Windows users get links from `install.ps1`.
