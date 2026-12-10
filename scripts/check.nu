# Next to this file, known at parse time: right both when run (nu scripts/check.nu) and when imported (use).
const check_ps1 = path self check.ps1

# Runs this config's checks: formatting, a headless start in each host, and the tests.
#
# A wrapper around check.ps1, which does the work; the arguments are the same. With none, runs every check.
#   format  stylua --check . (stylua . with --fix)
#   start   a headless start in the terminal and as VSNeo; any output counts as a failure
#   docs    the generated documentation (doc/, from docs/) is current and its links resolve
#   tests   the mini.test files in tests/, one Neovim per file, --jobs at a time
# Every check uses the tests' data folders (.tests/xdg), so none installs anything into the Neovim you use.
# Exits 1 when a check fails.
#
# Lists are comma-separated text, as for check.ps1: nu passes a script's arguments as text, so a list<string> flag
# would only work after `use`.
#
# As a command in your shell: use scripts/check.nu; check --file clangd (and help check).
@example "every check" { nu scripts/check.nu }
@example "two test files, nothing else" { nu scripts/check.nu --file clangd,vcxproj }
@example "the check_dir cases of one file" { nu scripts/check.nu --file clangd --filter check_dir }
@example "format, then check both hosts start" { nu scripts/check.nu --only format,start --fix }
export def main [
  --only: string # Checks to run, comma-separated: format, start, docs, tests. Default: all, or tests with --file or --filter
  --file: string # Test files, comma-separated: a name (clangd), a file name (test_clangd.lua) or a path
  --filter: string # Only test cases whose name contains this text, ignoring case
  --jobs: int # Test files run at once, each in its own Neovim. Default 8; 1 prints each case as it runs
  --fix # Format with stylua and write the generated docs instead of checking them
] {
  mut args = []
  if $only != null { $args = $args ++ [-Only $only] }
  if $file != null { $args = $args ++ [-File $file] }
  if $filter != null { $args = $args ++ [-Filter $filter] }
  if $jobs != null { $args = $args ++ [-Jobs $jobs] }
  if $fix { $args = $args ++ [-Fix] }
  ^pwsh -NoProfile -File $check_ps1 ...$args
}
