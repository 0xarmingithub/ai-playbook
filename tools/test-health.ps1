<#
.SYNOPSIS
  Mutation test for tools/health.ps1. Exits 1 if health.ps1 misses any planted defect.

.DESCRIPTION
  Copies the repository (files git tracks, plus untracked files git does not ignore; never .git or
  machine-local files) to a temporary folder, turns the copy into a throwaway git repo, and runs the
  copy's health.ps1 for a baseline. It then plants ONE defect at a time, runs the check that should
  catch it (health.ps1 -Only <n>), and removes the defect. A check that cannot go red is not evidence,
  so each case must make health.ps1 go red in a way the baseline did not.

  The baseline is deliberately tolerant: while files are still being written, health.ps1 may already
  fail on the real repository (README not yet listing a new template). So this test does not require a
  green baseline. A case passes only when, after the defect is planted, health.ps1 (a) exits non-zero
  and (b) prints a detail line naming the planted defect that the baseline run did not print. A control
  case plants something that must stay allowed and passes only when nothing new is reported.

  Every check has at least one case. The scan test (6) and the engine test (11) are slow, so their cases
  replace the test script in the copy with a stub that fails and look for the stub's message: that shows
  health.ps1 turns a failing test script into a FAIL. A last block runs health.ps1 -Root against a tiny
  repository: it must judge that repository, and report the checks it cannot run as SKIP.

  Needs git on PATH (the copy must be a git repo so health.ps1 can list files). Runs under Windows
  PowerShell 5.1 and PowerShell 7. Scratch lives under the system temp folder and is removed at the end.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$PsExe = (Get-Process -Id $PID).Path   # the PowerShell that runs this file (Windows PowerShell or pwsh)
$Sep = [IO.Path]::DirectorySeparatorChar
$repo = Split-Path -Parent $PSScriptRoot
$tmp  = Join-Path ([IO.Path]::GetTempPath()) ('playbook-health-test-' + [guid]::NewGuid().ToString('N'))
$tmpNoGit = Join-Path ([IO.Path]::GetTempPath()) ('playbook-health-nogit-' + [guid]::NewGuid().ToString('N'))
$tmpBin = Join-Path ([IO.Path]::GetTempPath()) ('playbook-health-bin-' + [guid]::NewGuid().ToString('N'))
$tmpMini = Join-Path ([IO.Path]::GetTempPath()) ('playbook-health-mini-' + [guid]::NewGuid().ToString('N'))
$utf8 = New-Object Text.UTF8Encoding($false)
$fastChecks = '1,2,3,4,5,7,8,9,10,12'

function Get-NativePath([string]$root, [string]$rel) { return (Join-Path $root ($rel.Replace('/', $Sep))) }

function Invoke-Health {
  # Runs health.ps1 of the copy, optionally limited to some checks and pointed at another root.
  # Returns the exit code, the output lines and the failed count.
  param([string]$Root, [string]$Only = '', [string]$HealthRoot = '')
  $ErrorActionPreference = 'Continue'
  $healthArgs = @()
  if ($Only) { $healthArgs += @('-Only', $Only) }
  if ($HealthRoot) { $healthArgs += @('-Root', $HealthRoot) }
  $out = (& $PsExe -NoProfile -File (Get-NativePath $Root 'tools/health.ps1') @healthArgs 2>&1 | Out-String)
  $code = $LASTEXITCODE
  $lines = @(($out -split "`r?`n") | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ -match '\S' })
  $failed = -1
  if ($out -match 'failed (\d+)') { $failed = [int]$Matches[1] }
  return @{ Code = $code; Lines = $lines; Failed = $failed; Text = $out }
}

function Invoke-GitQuiet {
  # git may warn on stderr (line endings); judge nothing by it.
  $ErrorActionPreference = 'Continue'
  & git -C $tmp @args 2>&1 | Out-Null
}

function Sync-Index {
  # Makes the planted state visible to git ls-files in the copy.
  Invoke-GitQuiet add -A
}

# Undo log: files created by a case (deleted afterwards) and files modified or removed (restored afterwards).
$script:Created = @()
$script:Saved = @{}

function Add-PlantedFile {
  param([string]$Rel, [string]$Text)
  $full = Get-NativePath $tmp $Rel
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $full) | Out-Null
  if (Test-Path -LiteralPath $full -PathType Leaf) { throw ('cannot plant: {0} already exists in the copy' -f $Rel) }
  [IO.File]::WriteAllText($full, $Text, $utf8)
  $script:Created += $full
}

function Edit-PlantedFile {
  # Replaces a file's bytes by Transform(bytes), remembering the original so it can be restored.
  param([string]$Rel, [scriptblock]$Transform)
  $full = Get-NativePath $tmp $Rel
  if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('cannot plant: {0} does not exist in the copy' -f $Rel) }
  $orig = [IO.File]::ReadAllBytes($full)
  if (-not $script:Saved.ContainsKey($full)) { $script:Saved[$full] = $orig }
  [IO.File]::WriteAllBytes($full, [byte[]](& $Transform $orig))
}

function Edit-PlantedText {
  # Same as Edit-PlantedFile, for a transform that works on the text.
  param([string]$Rel, [scriptblock]$TextTransform)
  Edit-PlantedFile $Rel { param($b) $utf8.GetBytes([string](& $TextTransform $utf8.GetString($b))) }
}

function Remove-PlantedFile {
  param([string]$Rel)
  $full = Get-NativePath $tmp $Rel
  if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('cannot remove: {0} does not exist in the copy' -f $Rel) }
  if (-not $script:Saved.ContainsKey($full)) { $script:Saved[$full] = [IO.File]::ReadAllBytes($full) }
  Remove-Item -LiteralPath $full -Force
}

function Reset-Plants {
  foreach ($k in @($script:Saved.Keys)) { [IO.File]::WriteAllBytes($k, $script:Saved[$k]) }
  foreach ($f in $script:Created) { Remove-Item -LiteralPath $f -Recurse -Force -ErrorAction SilentlyContinue }
  # Remove folders that a case created and left empty.
  foreach ($f in $script:Created) {
    $d = Split-Path -Parent $f
    while ($d -and $d.Length -gt $tmp.Length -and (Test-Path -LiteralPath $d) -and @(Get-ChildItem -LiteralPath $d -Force).Count -eq 0) {
      Remove-Item -LiteralPath $d -Force; $d = Split-Path -Parent $d
    }
  }
  $script:Created = @(); $script:Saved = @{}
  Sync-Index
}

# Scripts that stand in for a slow test script. They fail loudly with a message nothing else prints.
$stubScanTest = "Write-Host 'stub scan test failure'`nexit 1`n"
$stubEngineTest = "Write-Host 'stub engine test failure'`nexit 1`n"
$stubChecker = "param([string]`$Path, [switch]`$ListOnly)`nWrite-Host '0 markers in 0 of 0 files'`nexit 0`n"
$secret = 'ghp_' + ('Q' * 36)

# Each case: Only = the check(s) to run; Plant makes the defect; Token must appear in a new detail line.
# Control = the planted thing must stay allowed. NoBaseline = no baseline run (the token is unique to the stub).
# Untracked = the planted file is left out of the git index. Gone = the file is deleted on disk but stays in the index.
# Swap = the file is replaced on disk by a folder of the same name but stays in the index.
$cases = @(
  @{ Name = 'invalid JSON file'; Only = '1'
     Token = 'tools/zz-plant-bad.json'
     Plant = { Add-PlantedFile 'tools/zz-plant-bad.json' "{ `"a`": `n" } },
  @{ Name = 'control: JSON with an empty property name (as in package-lock.json) parses'; Only = '1'; Control = $true
     Token = 'tools/zz-plant-emptykey.json'
     Plant = { Add-PlantedFile 'tools/zz-plant-emptykey.json' "{ `"packages`": { `"`": { `"name`": `"x`" } } }`n" } },
  @{ Name = 'invalid JSON that also has an empty property name (the second parser must not pass it)'; Only = '1'
     Token = 'tools/zz-plant-badempty.json'
     Plant = { Add-PlantedFile 'tools/zz-plant-badempty.json' "{ `"`": { `"a`": } }`n" } },
  @{ Name = 'non-ASCII byte in a tracked file'; Only = '2'
     Token = 'non-ASCII: docs/DESIGN.md'
     Plant = { Edit-PlantedFile 'docs/DESIGN.md' { param($b) $b + [byte[]](0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A) } } },
  @{ Name = 'non-ASCII byte in a file git does not track yet'; Only = '2'
     Token = 'non-ASCII: docs/zz-plant-untracked.md'
     Untracked = 'docs/zz-plant-untracked.md'
     Plant = { Add-PlantedFile 'docs/zz-plant-untracked.md' ("caf" + [char]0xE9 + "`n") } },
  @{ Name = 'non-ASCII byte in a file whose name has a non-ASCII letter'; Only = '2'
     Token = 'non-ASCII: docs/zz-plant-caf'
     Plant = { Add-PlantedFile ('docs/zz-plant-caf' + [char]0xE9 + '.md') ('caf' + [char]0xE9 + "`n") } },
  @{ Name = 'control: a tracked file deleted on disk (deletion not committed) is not reported'; Only = '2,12'; Control = $true
     Token = 'docs/zz-plant-gone.md'
     Gone = 'docs/zz-plant-gone.md'
     Plant = { Add-PlantedFile 'docs/zz-plant-gone.md' "will be removed`n" } },
  @{ Name = 'path git lists that is a folder on disk, not a file'; Only = '2'
     Token = 'listed by git but not found on disk: docs/zz-plant-swap.md'
     Swap = 'docs/zz-plant-swap.md'
     Plant = { Add-PlantedFile 'docs/zz-plant-swap.md' "will become a folder`n" } },
  @{ Name = 'byte order mark in a tracked file'; Only = '2'
     Token = 'BOM: docs/RESTORE.md'
     Plant = { Edit-PlantedFile 'docs/RESTORE.md' { param($b) [byte[]](0xEF, 0xBB, 0xBF) + $b } } },
  @{ Name = 'required file missing'; Only = '3'
     Token = 'missing: docs/MEMORY.md'
     Plant = { Remove-PlantedFile 'docs/MEMORY.md' } },
  @{ Name = 'machine-local JSON file tracked by git'; Only = '4'
     Token = 'tracked: tools/zz-plant.local.json'
     Plant = { Add-PlantedFile 'tools/zz-plant.local.json' "{ }`n"; Invoke-GitQuiet add -f -- 'tools/zz-plant.local.json' } },
  @{ Name = 'machine-local path no longer git-ignored'; Only = '4'
     Token = 'not git-ignored: tools/redact.local.json'
     Plant = { Edit-PlantedText '.gitignore' { param($t) ($t -split "`n" | Where-Object { $_.Trim() -ne 'tools/*.local.json' }) -join "`n" } } },
  @{ Name = 'secret in a documentation file (scan not clean)'; Only = '5'
     Token = 'docs/zz-plant-secret.md:1:github-token'
     Plant = { Add-PlantedFile 'docs/zz-plant-secret.md' ("token $secret`n") } },
  @{ Name = 'scan mutation test fails'; Only = '6'; NoBaseline = $true
     Token = 'stub scan test failure'
     Plant = { Edit-PlantedFile 'tools/test-scan.ps1' { param($b) $utf8.GetBytes($stubScanTest) } } },
  @{ Name = 'skill folder with no SKILL.md'; Only = '7'
     Token = 'zz-plant-nofile: no SKILL.md'
     Plant = { Add-PlantedFile 'shared/skills/zz-plant-nofile/notes.txt' "no skill file here`n" } },
  @{ Name = 'SKILL.md whose name differs from its folder'; Only = '7'
     Token = 'zz-plant-name: name'
     Plant = { Add-PlantedFile 'shared/skills/zz-plant-name/SKILL.md' "---`nname: some-other-name`ndescription: A planted skill.`n---`nBody.`n" } },
  @{ Name = 'SKILL.md with an empty description'; Only = '7'
     Token = 'zz-plant-desc: description is missing or empty'
     Plant = { Add-PlantedFile 'shared/skills/zz-plant-desc/SKILL.md' "---`nname: zz-plant-desc`ndescription:`n---`nBody.`n" } },
  @{ Name = 'SKILL.md frontmatter not closed'; Only = '7'
     Token = 'zz-plant-open: frontmatter is not closed'
     Plant = { Add-PlantedFile 'shared/skills/zz-plant-open/SKILL.md' "---`nname: zz-plant-open`ndescription: A planted skill.`nBody.`n" } },
  @{ Name = 'template file not named in README'; Only = '8'
     Token = 'templates/zz-plant-template.md'
     Plant = { Add-PlantedFile 'templates/zz-plant-template.md' "# Planted template`n" } },
  @{ Name = 'name only between two code spans in README'; Only = '8'
     Token = 'templates/zz-plant-between.md'
     Plant = {
       Add-PlantedFile 'templates/zz-plant-between.md' "# Planted template`n"
       Edit-PlantedFile 'README.md' { param($b) $b + $utf8.GetBytes("`n" + '`x` zz-plant-between.md `y`' + "`n") }
     } },
  @{ Name = 'tools script not named in README'; Only = '8'
     Token = 'tools/zz-plant-tool.ps1'
     Plant = { Add-PlantedFile 'tools/zz-plant-tool.ps1' "Write-Host 'planted'`n" } },
  @{ Name = 'top-level folder not named in README'; Only = '8'
     Token = 'top-level folder zz-plant-dir/'
     Plant = { Add-PlantedFile 'zz-plant-dir/notes.txt' "planted`n" } },
  @{ Name = 'wrong stated count in README'; Only = '9'
     Token = '99 shared skills'
     Plant = { Edit-PlantedFile 'README.md' { param($b) $add = $utf8.GetBytes("`nThis repository ships 99 shared skills.`n"); $b + $add } } },
  @{ Name = 'README states no count at all'; Only = '9'
     Token = 'README.md states no'
     Plant = { Edit-PlantedText 'README.md' { param($t) [regex]::Replace($t, '(?i)\b\d+(\s+(shared\s+skills?|skills?|templates?)\b)', 'several$1') } } },
  @{ Name = 'template checker never finds a marker'; Only = '10'
     Token = 'it exited 0, expected 1'
     Plant = { Edit-PlantedFile 'tools/check-templates.ps1' { param($b) $utf8.GetBytes($stubChecker) } } },
  @{ Name = 'engine test fails'; Only = '11'; NoBaseline = $true
     Token = 'stub engine test failure'
     Plant = { Edit-PlantedFile 'tools/test-engine.ps1' { param($b) $utf8.GetBytes($stubEngineTest) } } },
  @{ Name = 'real user-profile path in a documentation file'; Only = '12'
     Token = 'user-profile path: docs/zz-plant-path.md:1'
     Plant = { Add-PlantedFile 'docs/zz-plant-path.md' ('see C:\' + 'Users\jane\notes' + "`n") } },
  @{ Name = 'real user-profile path, Git Bash form'; Only = '12'
     Token = 'user-profile path: docs/zz-plant-gitbash.md:1'
     Plant = { Add-PlantedFile 'docs/zz-plant-gitbash.md' ('see /c/' + 'Users/jane/notes' + "`n") } },
  @{ Name = 'real user-profile path, WSL form'; Only = '12'
     Token = 'user-profile path: docs/zz-plant-wsl.md:1'
     Plant = { Add-PlantedFile 'docs/zz-plant-wsl.md' ('see /mnt/c/' + 'Users/jane/notes' + "`n") } },
  @{ Name = 'real user-profile path in a file whose name has a non-ASCII letter'; Only = '12'
     Token = 'user-profile path: docs/zz-plant-pth'
     Plant = { Add-PlantedFile ('docs/zz-plant-pth' + [char]0xE9 + '.md') ('see C:\' + 'Users\jane\notes' + "`n") } },
  @{ Name = 'control: placeholder user-profile paths stay allowed'; Only = '12'; Control = $true
     Token = 'docs/zz-plant-ok.md'
     Plant = { Add-PlantedFile 'docs/zz-plant-ok.md' ('see C:\' + 'Users\<name>\notes and %USERPROFILE%\x and C:/' + 'Users/you/y and /mnt/c/' + 'Users/<name>/z and /c/' + 'Users/you/w and /home/me/q' + "`n") } }
)

$results = @()
try {
  # Copy: tracked files plus untracked files that are not ignored (so work in progress is tested).
  $listed = @(& git -C $repo ls-files --cached --others --exclude-standard 2>$null)
  $copied = 0
  if ($LASTEXITCODE -eq 0 -and $listed.Count -gt 0) {
    foreach ($rel in ($listed | Sort-Object -Unique)) {
      $src = Get-NativePath $repo $rel
      if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { continue }
      $dst = Get-NativePath $tmp $rel
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
      Copy-Item -LiteralPath $src -Destination $dst -Force
      $copied++
    }
  }
  else {
    # git cannot list files: plain copy without .git. Ignored machine files are skipped by name.
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Get-ChildItem -LiteralPath $repo -Force | Where-Object { $_.Name -ne '.git' } | ForEach-Object {
      Copy-Item -LiteralPath $_.FullName -Destination $tmp -Recurse -Force
    }
    Get-ChildItem -LiteralPath $tmp -Recurse -Force -File | Where-Object { $_.Name -like '*.local.json' -or $_.Name -eq '.playbook-state.json' } | Remove-Item -Force
    $copied = @(Get-ChildItem -LiteralPath $tmp -Recurse -File -Force).Count
  }
  Invoke-GitQuiet init -q
  Sync-Index
  Write-Host ('Copied {0} files to a throwaway repo.' -f $copied)

  $base = Invoke-Health $tmp $fastChecks
  if ($base.Failed -lt 0) { Write-Host 'FAIL: baseline health.ps1 produced no summary line'; $base.Lines | ForEach-Object { Write-Host "  $_" }; exit 1 }
  Write-Host ('Baseline (checks {0}): exit {1}, {2} failed check(s). A red baseline is allowed; only the change is judged.' -f $fastChecks, $base.Code, $base.Failed)

  foreach ($c in $cases) {
    $state = 'FAIL'; $why = ''
    try {
      & $c.Plant
      Sync-Index
      # The file stays in the git index but is gone from the disk.
      if ($c.ContainsKey('Gone')) { Remove-Item -LiteralPath (Get-NativePath $tmp $c.Gone) -Force }
      # The path stays in the git index, but a folder now stands where the file was (git does not call that deleted).
      if ($c.ContainsKey('Swap')) {
        $swap = Get-NativePath $tmp $c.Swap
        Remove-Item -LiteralPath $swap -Force
        New-Item -ItemType Directory -Path $swap | Out-Null
        [IO.File]::WriteAllText((Join-Path $swap 'inner.txt'), "inside`n", $utf8)
      }
      if ($c.ContainsKey('Untracked')) {
        # The file must be left out of the index, or the case does not test untracked files.
        Invoke-GitQuiet rm --cached -q -- $c.Untracked
        $tracked = @(& git -C $tmp ls-files -- $c.Untracked 2>$null)
        if ($tracked.Count) { throw 'the untracked file is still in the git index' }
      }
      # Every check except the slow ones (6, 11) is in the baseline run, so its lines are the baseline for any case.
      $noBase = $c.ContainsKey('NoBaseline') -and $c.NoBaseline
      $baseLines = @()
      if (-not $noBase) { $baseLines = $base.Lines }
      $baseSet = @{}
      foreach ($l in $baseLines) { $baseSet[$l.Trim()] = $true }
      $preexisting = @($baseLines | Where-Object { $_.Contains($c.Token) })
      $after = Invoke-Health $tmp $c.Only
      $newLines = @($after.Lines | Where-Object { -not $baseSet.ContainsKey($_.Trim()) })
      $named = @($newLines | Where-Object { $_.Contains($c.Token) })
      $isControl = $c.ContainsKey('Control') -and $c.Control
      if ($after.Failed -lt 0) { $why = 'health.ps1 printed no summary line' }
      elseif ($preexisting.Count) { $why = 'the baseline already reported this token, so the case proves nothing' }
      elseif ($isControl) {
        if ($named.Count -or $after.Failed -ne 0 -or $after.Code -ne 0) { $why = ('the allowed value was reported: exit {0}, failed {1}' -f $after.Code, $after.Failed) }
        else { $state = 'PASS'; $why = ('allowed, nothing new reported, exit {0}' -f $after.Code) }
      }
      elseif ($after.Code -eq 0) { $why = 'health.ps1 still exited 0 with the defect planted' }
      elseif ($named.Count -eq 0) { $why = ('health.ps1 exited {0} but printed no new line naming "{1}"' -f $after.Code, $c.Token) }
      else { $state = 'PASS'; $why = ('exit {0}, {1} failed check(s) in this run' -f $after.Code, $after.Failed) }
    }
    catch { $why = ('test error: {0}' -f $_.Exception.Message) }
    finally { Reset-Plants }
    $results += @{ Name = $c.Name; State = $state }
    Write-Host ('[{0}] check {1}: {2} ({3})' -f $state, $c.Only, $c.Name, $why) -ForegroundColor $(if ($state -eq 'PASS') { 'Green' } else { 'Red' })
  }

  # Two paths that differ only in case are two files on Linux; the file list must keep both. The second path is put in the
  # index only (on Windows one file on disk answers to both names), so the count of files checked must grow by two.
  $countOf = { param($r) if ($r.Text -match 'ASCII only with no BOM \((\d+) files\)') { [int]$Matches[1] } else { -1 } }
  $count0 = & $countOf (Invoke-Health $tmp '2')
  $okCase = $false; $count1 = -1
  try {
    $blobId = ("same" | & git -C $tmp hash-object -w --stdin 2>$null)
    Add-PlantedFile 'docs/zz-Case.md' "same`n"
    if ($Sep -eq '/') { Add-PlantedFile 'docs/zz-case.md' "same`n" }
    Sync-Index
    if ($Sep -ne '/') { Invoke-GitQuiet -c core.ignorecase=false update-index --add --cacheinfo "100644,$blobId,docs/zz-case.md" }
    $count1 = & $countOf (Invoke-Health $tmp '2')
    $okCase = ($count0 -gt 0) -and ($count1 -eq ($count0 + 2))
  }
  finally { Invoke-GitQuiet rm --cached -q --ignore-unmatch -- 'docs/zz-case.md'; Reset-Plants }
  $results += @{ Name = 'file list keeps paths that differ only in case'; State = $(if ($okCase) { 'PASS' } else { 'FAIL' }) }
  Write-Host ('[{0}] file list keeps paths that differ only in case ({1} files before, {2} with the pair planted)' -f $(if ($okCase) { 'PASS' } else { 'FAIL' }), $count0, $count1) -ForegroundColor $(if ($okCase) { 'Green' } else { 'Red' })

  # The CI control step, run the way GitHub runs a pwsh step: the script is dot-sourced and then exits with the last native
  # exit code. The step must pass when the control works, and must fail when the control does not.
  $ymlLines = @(Get-Content -LiteralPath (Get-NativePath $tmp '.github/workflows/health.yml'))
  $at = -1; for ($i = 0; $i -lt $ymlLines.Count; $i++) { if ($ymlLines[$i] -match '^\s*- name: Control') { $at = $i; break } }
  $run = -1; if ($at -ge 0) { for ($i = $at; $i -lt $ymlLines.Count; $i++) { if ($ymlLines[$i] -match '^\s*run: \|\s*$') { $run = $i; break } } }
  $stepOk = $false; $stepWhy = 'control step not found in health.yml'
  if ($run -ge 0) {
    $body = @(); for ($i = $run + 1; $i -lt $ymlLines.Count -and ($ymlLines[$i] -match '^ {10}' -or $ymlLines[$i].Trim() -eq ''); $i++) { $body += ($ymlLines[$i] -replace '^ {10}', '') }
    $runStep = {
      param([string]$StepText)
      $f = Join-Path ([IO.Path]::GetTempPath()) ('playbook-ci-step-' + [guid]::NewGuid().ToString('N') + '.ps1')
      [IO.File]::WriteAllText($f, ("`$ErrorActionPreference = 'stop'`n" + $StepText + "`nif ((Test-Path -LiteralPath variable:\LASTEXITCODE)) { exit `$LASTEXITCODE }`n"), $utf8)
      Push-Location $tmp
      try { $ErrorActionPreference = 'Continue'; & $PsExe -NoProfile -Command ". '$f'" 2>&1 | Out-Null; return $LASTEXITCODE }
      finally { Pop-Location; Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    }
    $stepText = $body -join "`n"
    $goodCode = & $runStep $stepText
    $brokenCode = & $runStep ($stepText.Replace('-Only 2', '-Only 3'))
    $stepOk = ($goodCode -eq 0) -and ($brokenCode -ne 0)
    $stepWhy = ('a working control exits {0} (want 0), a control that cannot fail exits {1} (want non-zero)' -f $goodCode, $brokenCode)
  }
  $results += @{ Name = 'CI control step passes when it works and fails when it cannot fail'; State = $(if ($stepOk) { 'PASS' } else { 'FAIL' }) }
  Write-Host ('[{0}] CI control step as GitHub runs it ({1})' -f $(if ($stepOk) { 'PASS' } else { 'FAIL' }), $stepWhy) -ForegroundColor $(if ($stepOk) { 'Green' } else { 'Red' })

  # Sanity: after all plants are removed the copy must behave like the baseline again.
  $again = Invoke-Health $tmp $fastChecks
  $restored = ($again.Code -eq $base.Code -and $again.Failed -eq $base.Failed)
  $state = if ($restored) { 'PASS' } else { 'FAIL' }
  $results += @{ Name = 'copy restored to baseline after all cases'; State = $state }
  Write-Host ('[{0}] copy restored to baseline after all cases (exit {1}, failed {2})' -f $state, $again.Code, $again.Failed) -ForegroundColor $(if ($restored) { 'Green' } else { 'Red' })

  # -Root: health.ps1 of the copy judges another repository. It has no tools/health.ps1, so only the checks that
  # apply to any repository run, and the others must say SKIP.
  New-Item -ItemType Directory -Force -Path (Join-Path $tmpMini 'tools') | Out-Null
  [IO.File]::WriteAllText((Get-NativePath $tmpMini 'tools/manifest.json'), "{ `"roots`": { } }`n", $utf8)
  [IO.File]::WriteAllText((Get-NativePath $tmpMini '.gitignore'), "tools/*.local.json`n.playbook-state.json`n", $utf8)
  # A non-ASCII file is normal in another repository: the ASCII check (2) belongs to the public layout and must say SKIP.
  [IO.File]::WriteAllText((Get-NativePath $tmpMini 'notes.md'), ('caf' + [char]0xE9 + "`n"), $utf8)
  $ErrorActionPreference = 'Continue'
  & git -C $tmpMini init -q 2>&1 | Out-Null
  & git -C $tmpMini add -A 2>&1 | Out-Null
  $ErrorActionPreference = 'Stop'
  $good = Invoke-Health $tmp '' $tmpMini
  $okGood = ($good.Code -eq 0) -and ($good.Text -match '\[PASS\] JSON parses \(1 files\)') -and ($good.Text -match '\[SKIP\] Required files present') -and ($good.Text -match '\[SKIP\] Files are ASCII') -and ($good.Text -match 'skipped [1-9]')
  $results += @{ Name = '-Root: a clean other repository passes, layout checks (ASCII included) say SKIP'; State = $(if ($okGood) { 'PASS' } else { 'FAIL' }) }
  Write-Host ('[{0}] -Root: a clean other repository with a non-ASCII file passes and the layout checks say SKIP (exit {1})' -f $(if ($okGood) { 'PASS' } else { 'FAIL' }), $good.Code) -ForegroundColor $(if ($okGood) { 'Green' } else { 'Red' })
  if (-not $okGood) { $good.Lines | ForEach-Object { Write-Host "  $_" } }
  [IO.File]::WriteAllText((Get-NativePath $tmpMini 'tools/zz-mini-bad.json'), "{ `"a`": `n", $utf8)
  $bad = Invoke-Health $tmp '' $tmpMini
  $okBad = ($bad.Code -eq 1) -and ($bad.Text -match 'tools/zz-mini-bad\.json')
  $results += @{ Name = '-Root: a defect in the other repository fails'; State = $(if ($okBad) { 'PASS' } else { 'FAIL' }) }
  Write-Host ('[{0}] -Root: a defect planted in the other repository is named and fails (exit {1})' -f $(if ($okBad) { 'PASS' } else { 'FAIL' }), $bad.Code) -ForegroundColor $(if ($okBad) { 'Green' } else { 'Red' })
  if (-not $okBad) { $bad.Lines | ForEach-Object { Write-Host "  $_" } }
  $none = Invoke-Health $tmp '' (Join-Path $tmpMini 'does-not-exist')
  $okNone = ($none.Code -eq 2)
  $results += @{ Name = '-Root: a missing folder exits 2'; State = $(if ($okNone) { 'PASS' } else { 'FAIL' }) }
  Write-Host ('[{0}] -Root: a folder that does not exist exits 2 (exit {1})' -f $(if ($okNone) { 'PASS' } else { 'FAIL' }), $none.Code) -ForegroundColor $(if ($okNone) { 'Green' } else { 'Red' })

  # When git is installed but cannot list the files (not a repository, git error, a git that cannot be started), checks 2, 4
  # and 12 must FAIL with the reason; a skipped check exits 0 and hides the problem. Without any git on PATH they still SKIP.
  function Add-Verdict([string]$Name, [bool]$Ok, [string]$Detail) {
    $script:results += @{ Name = $Name; State = $(if ($Ok) { 'PASS' } else { 'FAIL' }) }
    Write-Host ('[{0}] {1} ({2})' -f $(if ($Ok) { 'PASS' } else { 'FAIL' }), $Name, $Detail) -ForegroundColor $(if ($Ok) { 'Green' } else { 'Red' })
  }
  function Invoke-HealthWithPath([string]$PathValue, [string]$Only) {
    $oldPath = $env:PATH
    $env:PATH = $PathValue
    try { return (Invoke-Health $tmp $Only) } finally { $env:PATH = $oldPath }
  }
  New-Item -ItemType Directory -Force -Path (Join-Path $tmpNoGit 'tools') | Out-Null
  [IO.File]::WriteAllText((Get-NativePath $tmpNoGit 'tools/manifest.json'), "{ `"roots`": { } }`n", $utf8)
  $ng = Invoke-Health $tmp '' $tmpNoGit
  $okNg = ($ng.Code -eq 1) -and ($ng.Text -match '\[FAIL\] Files are ASCII') -and ($ng.Text -match '\[FAIL\] Machine-local') -and ($ng.Text -match 'git ls-files') -and ($ng.Text -notmatch '\[SKIP\] (Files are ASCII|Machine-local)')
  Add-Verdict 'git cannot list the files (not a repository): checks 2 and 4 FAIL with the reason' $okNg ('exit {0}' -f $ng.Code)
  if (-not $okNg) { $ng.Lines | ForEach-Object { Write-Host "  $_" } }

  New-Item -ItemType Directory -Force -Path $tmpBin | Out-Null
  $sysPath = $(if ($Sep -eq '\') { Join-Path $env:SystemRoot 'System32' } else { '' })
  $noGit = Invoke-HealthWithPath ($tmpBin + [IO.Path]::PathSeparator + $sysPath) '2'
  $okNoGit = ($noGit.Code -eq 0) -and ($noGit.Text -match '\[SKIP\] Files are ASCII') -and ($noGit.Text -match 'not installed')
  Add-Verdict 'no git on PATH: check 2 still says SKIP, naming why' $okNoGit ('exit {0}' -f $noGit.Code)
  if (-not $okNoGit) { $noGit.Lines | ForEach-Object { Write-Host "  $_" } }

  if ($Sep -eq '\') {
    # A git that only exists as git.cmd: `& git` runs it, so the file list must work with it too.
    $gitExe = (Get-Command git -CommandType Application | Select-Object -First 1).Source
    [IO.File]::WriteAllText((Join-Path $tmpBin 'git.cmd'), ('@"' + $gitExe + '" %*' + "`r`n"), $utf8)
    $viaCmd = Invoke-HealthWithPath ($tmpBin + ';' + $sysPath) '2'
    $okCmd = ($viaCmd.Code -eq 0) -and ($viaCmd.Text -match '\[PASS\] Files are ASCII')
    Add-Verdict 'a git that is only git.cmd still lists the files (check 2 passes)' $okCmd ('exit {0}' -f $viaCmd.Code)
    if (-not $okCmd) { $viaCmd.Lines | ForEach-Object { Write-Host "  $_" } }
  }
  else { Write-Host 'NOTE: the git.cmd case needs Windows and was not run' }
}
finally {
  Remove-Item -LiteralPath $tmpNoGit -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $tmpBin -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $tmpMini -Recurse -Force -ErrorAction SilentlyContinue
}

$bad = @($results | Where-Object { $_.State -ne 'PASS' }).Count
Write-Host ''
if ($bad -gt 0 -or $results.Count -eq 0) { Write-Host ('FAIL: {0} of {1} cases failed' -f $bad, $results.Count) -ForegroundColor Red; exit 1 }
Write-Host ('PASS: {0} of {0} cases passed (planted defects caught, controls allowed)' -f $results.Count) -ForegroundColor Green
exit 0
