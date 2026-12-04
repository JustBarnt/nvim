#Requires -Version 7
# Runs every check for this config: formatting, a headless start in each host, then the tests.
# Exits 1 when any check fails. Run from anywhere: pwsh scripts/check.ps1

$root = Split-Path $PSScriptRoot -Parent
$failed = [System.Collections.Generic.List[string]]::new()

# Neovim finds a config at $XDG_CONFIG_HOME/$NVIM_APPNAME, so pointing both at this folder checks this checkout,
# whatever it is named (nvim-next during the rewrite, nvim after the merge).
# Data, state and cache go to the tests' folders, and NVIM_CONFIG_TEST skips parser installs, so a check never
# installs plugins or parsers into the Neovim you use. Same environment as tests/minit.lua.
# Neovim bundles only a few parsers. Tests for other languages (PHP in tests/test_dataflow_php.lua) read the ones the
# terminal config installed, from the real data folder: read only, the check still installs nothing.
$parserSite = (& nvim --headless --clean -c 'lua io.stdout:write(vim.fn.stdpath("data") .. "/site")' -c 'qa' 2>&1 |
    Out-String).Trim()
$checkEnv = @{
  NVIM_TEST_PARSERS = $parserSite
  NVIM_APPNAME     = Split-Path $root -Leaf
  XDG_CONFIG_HOME  = Split-Path $root -Parent
  XDG_DATA_HOME    = Join-Path $root '.tests/xdg/data'
  XDG_STATE_HOME   = Join-Path $root '.tests/xdg/state'
  XDG_CACHE_HOME   = Join-Path $root '.tests/xdg/cache'
  NVIM_CONFIG_TEST = '1'
}
$saved = @{}
foreach ($name in $checkEnv.Keys) {
  $saved[$name] = [Environment]::GetEnvironmentVariable($name)
  [Environment]::SetEnvironmentVariable($name, $checkEnv[$name])
}

function Invoke-Check {
  param(
    [string]$Name,
    [scriptblock]$Run,
    # A headless start prints nothing when the config is clean, so any output counts as a failure.
    [switch]$FailOnOutput
  )
  $output = (& $Run 2>&1 | Out-String).Trim()
  $ok = $LASTEXITCODE -eq 0 -and -not ($FailOnOutput -and $output)
  if ($ok) {
    Write-Host "PASS  $Name"
  } else {
    Write-Host "FAIL  $Name (exit $LASTEXITCODE)"
    if ($output) { Write-Host $output }
    $failed.Add($Name)
  }
}

Push-Location $root
try {
  Invoke-Check 'stylua' { stylua --check . }
  Invoke-Check 'terminal start' { nvim --headless '+qa' } -FailOnOutput
  Invoke-Check 'vsneo start' { nvim --headless --cmd 'let g:vsneo = 1' '+qa' } -FailOnOutput
  Invoke-Check 'tests' { nvim --headless --noplugin -u tests/minit.lua -c 'lua MiniTest.run()' }
} finally {
  Pop-Location
  # A $null value removes the variable, so ones that were unset before end up unset again.
  foreach ($name in $saved.Keys) {
    [Environment]::SetEnvironmentVariable($name, $saved[$name])
  }
}

if ($failed.Count -gt 0) {
  Write-Host "`n$($failed.Count) check(s) failed: $($failed -join ', ')"
  exit 1
}
Write-Host "`nAll checks passed."
