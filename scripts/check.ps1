<#
.SYNOPSIS
Runs this config's checks: formatting, a headless start in each host, and the tests.

.DESCRIPTION
With no arguments, runs every check: what CLAUDE.md asks for before a change is called done.

  format  stylua --check . (stylua . with -Fix)
  start   a headless start in the terminal and as VSNeo (g:vsneo set); any output counts as a failure
  docs    the generated documentation (doc/, from docs/) is current and its links resolve (written with -Fix)
  tests   the mini.test files in tests/, one Neovim per file, -Jobs at a time (tests/run.lua)

Every check runs with the tests' data folders (.tests/xdg) and NVIM_CONFIG_TEST=1, so none installs plugins or parsers
into the Neovim you use. Runs from any folder. Exits 1 when a check fails.

Lists (-Only, -File) take commas, as one argument or several: -File clangd,vcxproj works from pwsh and from Nushell.

.PARAMETER Only
The checks to run: format, start, docs, tests. Default: all four, or only tests when -File or -Filter is given.

.PARAMETER File
Test files to run instead of all of them: a name (clangd), a file name (test_clangd.lua) or a path.

.PARAMETER Filter
Runs only the test cases whose name contains this text, ignoring case. A case's name is its sets and its own name,
joined by " | ", as in: command | nothing found: plain clangd and one notification.

.PARAMETER Jobs
How many test files run at once, each in its own Neovim. Default 8: every file also starts child Neovims, so more
than half the CPUs ran slower. 1 runs them all in one Neovim, as before, and prints each case's result as it finishes.

.PARAMETER Fix
Formats with stylua instead of checking the formatting, and writes the generated documentation instead of checking it.

.EXAMPLE
pwsh scripts/check.ps1
Every check.

.EXAMPLE
pwsh scripts/check.ps1 -File clangd,vcxproj
The tests in tests/test_clangd.lua and tests/test_vcxproj.lua, nothing else.

.EXAMPLE
pwsh scripts/check.ps1 -File clangd -Filter check_dir
The check_dir cases of tests/test_clangd.lua.

.EXAMPLE
pwsh scripts/check.ps1 -File statusline -Jobs 1
One file in one Neovim, its results printed case by case as they run.

.EXAMPLE
pwsh scripts/check.ps1 -Only format,start -Fix
Formats the code, then checks both hosts start cleanly.

.NOTES
From Nushell: scripts/check.nu takes the same arguments (nu scripts/check.nu --help).
#>
#Requires -Version 7
# Get-Help reads the block above only when it is the first thing in the file, so #Requires comes after it.
[CmdletBinding()]
param(
  [string[]]$Only,
  [string[]]$File,
  [string]$Filter,
  [ValidateRange(1, 64)]
  [int]$Jobs = 8,
  [switch]$Fix
)

$root = Split-Path $PSScriptRoot -Parent
$checks = 'format', 'start', 'docs', 'tests'

# pwsh -File (how Nushell and cmd start a script) passes "a,b" as one string, not a list, so commas are split here.
$Only = @($Only -split ',' | ForEach-Object Trim | Where-Object { $_ })
$File = @($File -split ',' | ForEach-Object Trim | Where-Object { $_ })
foreach ($name in $Only) {
  if ($name -notin $checks) {
    Write-Error "Unknown check '$name'. Checks: $($checks -join ', ')." -ErrorAction Continue
    exit 2
  }
}
if ($Only.Count -eq 0) {
  $Only = if ($File.Count -gt 0 -or $Filter) { @('tests') } else { $checks }
}

# Test files as paths from the repo root, checked before anything runs.
$testFiles = foreach ($name in $File) {
  $candidates = @($name, "tests/$name", "tests/$name.lua", "tests/test_$name.lua") |
    ForEach-Object { Join-Path $root $_ }
  $found = $candidates | Where-Object { Test-Path $_ -PathType Leaf } | Select-Object -First 1
  if (-not $found) {
    Write-Error "No test file for '$name'. Tried: tests/test_$name.lua, tests/$name, $name." -ErrorAction Continue
    exit 2
  }
  [IO.Path]::GetRelativePath($root, (Resolve-Path $found)) -replace '\\', '/'
}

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
  NVIM_APPNAME      = Split-Path $root -Leaf
  XDG_CONFIG_HOME   = Split-Path $root -Parent
  XDG_DATA_HOME     = Join-Path $root '.tests/xdg/data'
  XDG_STATE_HOME    = Join-Path $root '.tests/xdg/state'
  XDG_CACHE_HOME    = Join-Path $root '.tests/xdg/cache'
  NVIM_CONFIG_TEST  = '1'
  # Read by tests/minit.lua. Through the environment, so no Lua quoting reaches the command line. Empty unsets them.
  NVIM_TEST_FILES   = $testFiles -join ';'
  NVIM_TEST_FILTER  = $Filter
  NVIM_TEST_JOBS    = "$Jobs"
}
$saved = @{}
foreach ($name in $checkEnv.Keys) {
  $saved[$name] = [Environment]::GetEnvironmentVariable($name)
  [Environment]::SetEnvironmentVariable($name, $checkEnv[$name])
}

$failed = [System.Collections.Generic.List[string]]::new()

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

# A check whose output goes straight to the terminal as it runs, as a build's test suite does: mini.test writes each
# case's result the moment it finishes. Run through pwsh's pipeline, the output would arrive a line at a time (a
# file's whole line of results at once) or, captured, only at the end. A child process with no redirection writes to
# the same console. It inherits the check's environment, set above.
function Invoke-LiveCheck {
  param(
    [string]$Name,
    [string]$Exe,
    [string[]]$Arguments
  )
  Write-Host "RUN   $Name"
  $info = [Diagnostics.ProcessStartInfo]::new($Exe)
  # ArgumentList quotes each argument itself: "lua MiniTest.run()" stays one argument.
  foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
  $info.WorkingDirectory = $root
  $info.UseShellExecute = $false
  $process = [Diagnostics.Process]::Start($info)
  $process.WaitForExit()
  if ($process.ExitCode -eq 0) {
    Write-Host "PASS  $Name"
  } else {
    Write-Host "FAIL  $Name (exit $($process.ExitCode))"
    $failed.Add($Name)
  }
}

Push-Location $root
try {
  if ('format' -in $Only) {
    if ($Fix) {
      Invoke-Check 'stylua (fix)' { stylua . }
    } else {
      Invoke-Check 'stylua' { stylua --check . }
    }
  }
  if ('start' -in $Only) {
    Invoke-Check 'terminal start' { nvim --headless '+qa' } -FailOnOutput
    Invoke-Check 'vsneo start' { nvim --headless --cmd 'let g:vsneo = 1' '+qa' } -FailOnOutput
  }
  if ('docs' -in $Only) {
    # Needs no plugins: the generator reads docs/ and writes doc/ (scripts/docs.lua).
    if ($Fix) {
      Invoke-Check 'docs (write)' { nvim --headless --clean -l scripts/docs.lua write }
    } else {
      Invoke-Check 'docs' { nvim --headless --clean -l scripts/docs.lua check }
    }
  }
  if ('tests' -in $Only) {
    $label = if ($testFiles -or $Filter) { 'tests (selected)' } else { 'tests' }
    if ($Jobs -gt 1) {
      # tests/run.lua starts one Neovim per file and prints each file's results when it finishes.
      Invoke-LiveCheck $label 'nvim' @('--headless', '--clean', '-l', 'tests/run.lua')
    } else {
      Invoke-LiveCheck $label 'nvim' @('--headless', '--noplugin', '-u', 'tests/minit.lua', '-c', 'lua MiniTest.run()')
    }
  }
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
