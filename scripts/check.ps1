#Requires -Version 7
# Runs every check for this config: formatting, a headless start in each host, then the tests.
# Exits 1 when any check fails. Run from anywhere: pwsh scripts/check.ps1

$root = Split-Path $PSScriptRoot -Parent
$failed = [System.Collections.Generic.List[string]]::new()

# Neovim finds a config at $XDG_CONFIG_HOME/$NVIM_APPNAME, so pointing both at this folder checks this checkout,
# whatever it is named (nvim-next during the rewrite, nvim after the merge).
$saved = @{ NVIM_APPNAME = $env:NVIM_APPNAME; XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME }
$env:NVIM_APPNAME = Split-Path $root -Leaf
$env:XDG_CONFIG_HOME = Split-Path $root -Parent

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
  $env:NVIM_APPNAME = $saved.NVIM_APPNAME
  $env:XDG_CONFIG_HOME = $saved.XDG_CONFIG_HOME
}

if ($failed.Count -gt 0) {
  Write-Host "`n$($failed.Count) check(s) failed: $($failed -join ', ')"
  exit 1
}
Write-Host "`nAll checks passed."
