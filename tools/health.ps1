<#
.SYNOPSIS
  Checks this repository against its own invariants. Exits non-zero on any FAIL.

.DESCRIPTION
  Run after every change to this repository. Each check either passes, fails, or reports SKIP
  when it cannot run here. SKIP is never counted as a pass. Runs under Windows PowerShell 5.1 and
  PowerShell 7 (Windows or Linux), and never needs a path outside the repository it checks, so it
  passes on a fresh clone.

  Checks:
    1. Every JSON file under tools/ and templates/ parses (an invalid escape here once broke status).
    2. Every file git tracks or would add (untracked and not ignored) is ASCII-only with no byte order mark, and every
       path git lists exists on disk (a listed-but-missing path is a FAIL, not a skip). A tracked file deleted on disk
       (a deletion not yet committed) is left out of this check and of check 12.
    3. The required documents and tools are present.
    4. Machine-local files are git-ignored and not tracked.
    5. The sensitive-data scan is clean on this repository.
    6. The mutation test of the scan passes (tools/test-scan.ps1).
    7. Every folder under shared/skills has a SKILL.md with a matching name and a description.
    8. README.md names every skill folder, every file under templates/, docs/ and examples/, every tools/*.ps1,
       every file under .githooks/ and every top-level folder. A name counts only inside backticks or a link target.
    9. Counts stated in README.md ("N shared skills", "N skills", "N templates") match the disk. A README that
       states no such count FAILS: rewording it must not switch the check off.
   10. tools/check-templates.ps1 works: it finds markers in templates/ and none in a clean file.
   11. tools/test-engine.ps1, when present, exits 0.
   12. No documentation file holds a real Windows user-profile path (drive, Users, a name; also the Git Bash form
       /c/Users/<name> and the WSL form /mnt/c/Users/<name>). A placeholder such as <name>, %USERPROFILE% or
       $env:USERPROFILE is fine.

.PARAMETER Root
  Check another repository instead of the one this script lives in. Checks 1, 4, 5 and 7 apply to any repository
  (5 needs the root's own tools/playbook.ps1). Checks 2, 3, 6, 8, 9, 10, 11 and 12 describe the public repository layout
  and run only when the root has tools/health.ps1; otherwise they report SKIP. Check 2 still FAILs on any root when git
  is installed but cannot list the files.

.PARAMETER Only
  Comma-separated check numbers to run, for example "2,5". The test of this script uses it to run one check at a time.
  The default is every check.

.EXAMPLE
  powershell -NoProfile -File tools\health.ps1
  pwsh -NoProfile -File tools/health.ps1 -Root /path/to/another/clone
#>
[CmdletBinding()]
param(
  [string]$Root,
  [string]$Only
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$PsExe = (Get-Process -Id $PID).Path   # the PowerShell that runs this file (Windows PowerShell or pwsh)
if ($Root) {
  if (-not (Test-Path -LiteralPath $Root -PathType Container)) { Write-Host ('Root not found: {0}' -f $Root); exit 2 }
  $repo = (Resolve-Path -LiteralPath $Root).ProviderPath
  # A drive root such as C:\ must keep its separator: without it, C: means the current folder on that drive.
  if ($repo.Length -gt 3 -or $repo -notmatch '^[A-Za-z]:[\\/]$') { $repo = $repo.TrimEnd([char[]]'\/') }
}
else { $repo = Split-Path -Parent $PSScriptRoot }
$Sep = [IO.Path]::DirectorySeparatorChar
$utf8 = New-Object Text.UTF8Encoding($false)
$onlySet = @($Only -split '[\s,]+' | Where-Object { $_ } | ForEach-Object { [int]$_ })
$script:Failed = 0
$script:Passed = 0
$script:Skipped = 0

function Test-Wanted([int]$n) { return (($onlySet.Count -eq 0) -or ($onlySet -contains $n)) }

function Write-Check {
  param([string]$State, [string]$Name, [string[]]$Detail = @())
  $color = switch ($State) { 'PASS' { 'Green' } 'FAIL' { 'Red' } default { 'Yellow' } }
  Write-Host ('[{0}] {1}' -f $State, $Name) -ForegroundColor $color
  foreach ($d in $Detail) { Write-Host ('       {0}' -f $d) }
  switch ($State) { 'PASS' { $script:Passed++ } 'FAIL' { $script:Failed++ } default { $script:Skipped++ } }
}

# A repository-relative path written with forward slashes, as a path for this OS.
function Get-RepoPath([string]$rel) { return (Join-Path $repo ($rel.Replace('/', $Sep))) }

function Read-Utf8([string]$path) { return [IO.File]::ReadAllText($path, $utf8) }

function Get-GitList([string[]]$GitArgs) {
  # Returns Ok, Missing (git is not installed), Reason and Files. Names come back raw and UTF-8 decoded (-z with quotepath
  # off): git would otherwise print a non-ASCII name quoted, and the file would be skipped. git is run the way `& git`
  # runs it, so a git that exists only as git.cmd works too. A failure is reported, never turned into an empty list.
  $r = @{ Ok = $false; Missing = $false; Reason = ''; Files = @() }
  $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $git) { $r.Missing = $true; $r.Reason = 'git is not installed or not on PATH'; return $r }
  $savedPref = $ErrorActionPreference
  $savedEnc = [Console]::OutputEncoding
  try {
    $ErrorActionPreference = 'Continue'
    try { [Console]::OutputEncoding = $utf8 } catch { }
    $out = & $git.Source -C $repo -c core.quotepath=off @GitArgs -z 2>&1
    $code = $LASTEXITCODE
    if ($code -ne 0) {
      $err = @($out | ForEach-Object { "$_" } | Where-Object { $_ -match '\S' } | Select-Object -First 1)
      $r.Reason = ('git {0} failed with exit code {1}{2}' -f $GitArgs[0], $code, $(if ($err.Count) { ': ' + $err[0].Trim() } else { '' }))
      return $r
    }
    $text = (@($out | ForEach-Object { "$_" })) -join "`n"
    $r.Files = @($text.Split([char]0) | Where-Object { $_ })
    $r.Ok = $true
  }
  catch { $r.Reason = ('git could not be run: ' + $_.Exception.Message.Split("`n")[0]) }
  finally {
    $ErrorActionPreference = $savedPref
    try { [Console]::OutputEncoding = $savedEnc } catch { }
  }
  return $r
}

$gitTracked = Get-GitList @('ls-files')
# Tracked files plus untracked files that are not ignored: what the next `git add` would take.
$gitCandidates = Get-GitList @('ls-files', '--cached', '--others', '--exclude-standard')
# Files still in the index but deleted on disk (a deletion not yet committed). They are left out of the checks that read
# file contents. If this list cannot be read, nothing is left out, so such a file still shows as missing.
$gitDeleted = Get-GitList @('ls-files', '--deleted')
$deletedSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
if ($gitDeleted.Ok) { foreach ($d in $gitDeleted.Files) { [void]$deletedSet.Add($d) } }
$tracked = $null; $candidates = $null
if ($gitTracked.Ok) { $tracked = @($gitTracked.Files) }
# Case-sensitive, so two paths that differ only in case (two files on Linux) are both kept.
if ($gitCandidates.Ok) { $candidates = @($gitCandidates.Files | Where-Object { -not $deletedSet.Contains($_) } | Sort-Object -Unique -CaseSensitive) }

# A check that needs the file list: SKIP when git is not installed, FAIL (with git's reason) when git is there but cannot list.
function Write-NoListCheck([string]$Name, $GitResult) {
  if ($GitResult.Missing) { Write-Check 'SKIP' $Name @($GitResult.Reason) }
  else { Write-Check 'FAIL' $Name @($GitResult.Reason) }
}

# The layout checks (2, 3, 6, 8, 9, 10, 11, 12) describe the public repository; another root runs them only when it has the same tooling.
$publicLayout = Test-Path -LiteralPath (Get-RepoPath 'tools/health.ps1') -PathType Leaf
$layoutSkip = @('this root has no tools/health.ps1, so it does not have the public repository layout this check describes')

function Get-JsonError([string]$Text) {
  # Returns $null when the text parses, else the parser's first error line. Windows PowerShell's ConvertFrom-Json refuses
  # an empty property name, which is valid JSON (package-lock.json has one); only text with such a name gets a second parser.
  try { [void]($Text | ConvertFrom-Json); return $null }
  catch { $first = $_.Exception.Message.Split("`n")[0] }
  if ($Text -notmatch '""\s*:') { return $first }
  try {
    if ($PSVersionTable.PSEdition -eq 'Core') { [void]($Text | ConvertFrom-Json -AsHashtable) }
    else {
      Add-Type -AssemblyName System.Web.Extensions
      $js = New-Object System.Web.Script.Serialization.JavaScriptSerializer
      $js.MaxJsonLength = [int]::MaxValue; $js.RecursionLimit = 1000
      [void]$js.DeserializeObject($Text)
    }
    return $null
  }
  catch { return $first }
}

# 1. JSON parses
if (Test-Wanted 1) {
  $jsonDirs = @('tools', 'templates' | ForEach-Object { Get-RepoPath $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Container })
  $jsonFiles = @()
  if ($jsonDirs.Count) { $jsonFiles = @(Get-ChildItem -LiteralPath $jsonDirs -Filter *.json -File -Recurse) }
  $badJson = @()
  foreach ($f in $jsonFiles) {
    $jsonErr = Get-JsonError (Read-Utf8 $f.FullName)
    if ($null -ne $jsonErr) { $badJson += ('{0}: {1}' -f $f.FullName.Substring($repo.Length + 1).Replace('\', '/'), $jsonErr) }
  }
  if ($jsonFiles.Count -eq 0) { Write-Check 'SKIP' 'JSON parses' @('no JSON files found under tools/ or templates/') }
  else { Write-Check ($(if ($badJson.Count) { 'FAIL' } else { 'PASS' })) ('JSON parses ({0} files)' -f $jsonFiles.Count) $badJson }
}

# 2. ASCII only, no BOM, for tracked and not-yet-tracked files
if (Test-Wanted 2) {
  # A git that cannot list files is reported first, on any root; only then does another root's layout make this a SKIP.
  if ($null -eq $candidates) { Write-NoListCheck 'Files are ASCII only with no BOM' $gitCandidates }
  elseif (-not $publicLayout) { Write-Check 'SKIP' 'Files are ASCII only with no BOM' $layoutSkip }
  else {
    $nonAscii = @(); $boms = @(); $gone = @()
    foreach ($rel in $candidates) {
      $path = Get-RepoPath $rel
      if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $gone += $rel; continue }
      $bytes = [IO.File]::ReadAllBytes($path)
      if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $boms += $rel }
      $n = 0; $line = 1; $firstLine = 0
      foreach ($b in $bytes) {
        if ($b -gt 0x7F) { if ($n -eq 0) { $firstLine = $line }; $n++ }
        elseif ($b -eq 0x0A) { $line++ }
      }
      if ($n -gt 0) { $nonAscii += ('{0} ({1} non-ASCII bytes, first on line {2})' -f $rel, $n, $firstLine) }
    }
    $detail = @($nonAscii | ForEach-Object { 'non-ASCII: ' + $_ }) + @($boms | ForEach-Object { 'BOM: ' + $_ }) + @($gone | ForEach-Object { 'listed by git but not found on disk: ' + $_ })
    Write-Check ($(if ($detail.Count) { 'FAIL' } else { 'PASS' })) ('Files are ASCII only with no BOM ({0} files)' -f $candidates.Count) $detail
  }
}

# 3. Required documents and tools
if (Test-Wanted 3) {
  if (-not $publicLayout) { Write-Check 'SKIP' 'Required files present' $layoutSkip }
  else {
    $required = @('README.md', 'LICENSE', 'docs/DESIGN.md', 'docs/SHARING.md', 'docs/THIRD-PARTY.md', 'docs/RESTORE.md',
      'tools/playbook.ps1', 'tools/scan-allow.txt', 'tools/manifest.json', 'tools/test-scan.ps1', 'tools/health.ps1',
      'templates/global-CLAUDE.md', 'templates/workspace-CLAUDE.md', 'templates/manifest.example.json',
      'tools/check-templates.ps1', 'tools/test-health.ps1', 'tools/test-engine.ps1',
      'docs/LOADING.md', 'docs/SKILLS.md', 'docs/MEMORY.md',
      'templates/working-reference.md', 'templates/gotchas-template.md', 'examples/filled-global-CLAUDE.md',
      '.githooks/pre-commit', '.github/workflows/health.yml',
      'shared/skills/end-of-session/SKILL.md', 'shared/skills/session-start/SKILL.md',
      'shared/skills/pre-close-verification/SKILL.md', 'shared/skills/branch-hygiene/SKILL.md',
      'shared/skills/directional-prompting/SKILL.md', 'shared/skills/transcript-memory-wiki/SKILL.md', 'shared/skills/prod-deploy/SKILL.md')
    $missing = @($required | Where-Object { -not (Test-Path -LiteralPath (Get-RepoPath $_) -PathType Leaf) })
    Write-Check ($(if ($missing.Count) { 'FAIL' } else { 'PASS' })) ('Required files present ({0})' -f $required.Count) ($missing | ForEach-Object { 'missing: ' + $_ })
  }
}

# 4. Machine-local files are ignored and not tracked
if (Test-Wanted 4) {
  if ($null -eq $tracked) { Write-NoListCheck 'Machine-local files are ignored and not tracked' $gitTracked }
  else {
    $leaks = @($tracked | Where-Object { $_ -like 'tools/*.local.json' -or $_ -eq '.playbook-state.json' })
    $unignored = @()
    foreach ($probe in @('tools/redact.local.json', '.playbook-state.json')) {
      & git -C $repo check-ignore -q -- $probe 2>$null
      if ($LASTEXITCODE -ne 0) { $unignored += $probe }
    }
    $detail = @($leaks | ForEach-Object { 'tracked: ' + $_ }) + @($unignored | ForEach-Object { 'not git-ignored: ' + $_ })
    Write-Check ($(if ($detail.Count) { 'FAIL' } else { 'PASS' })) 'Machine-local files are ignored and not tracked' $detail
  }
}

# 5. Sensitive-data scan on this repository
if (Test-Wanted 5) {
  $engine = Get-RepoPath 'tools/playbook.ps1'
  if (-not (Test-Path -LiteralPath $engine -PathType Leaf)) { Write-Check 'SKIP' 'Sensitive-data scan is clean' @('the root has no tools/playbook.ps1') }
  else {
    $scanOut = (& $PsExe -NoProfile -File $engine scan 2>&1 | Out-String)
    if ($scanOut -match 'Scan: clean') { Write-Check 'PASS' 'Sensitive-data scan is clean' }
    else { Write-Check 'FAIL' 'Sensitive-data scan is clean' @(($scanOut -split "`r?`n") | Where-Object { $_ -match '^\s+\S+:\d+:' }) }
  }
}

# 6. Mutation test of the scan
if (Test-Wanted 6) {
  if (-not $publicLayout) { Write-Check 'SKIP' 'Scan mutation test (planted values)' $layoutSkip }
  else {
    $mutOut = (& $PsExe -NoProfile -File (Get-RepoPath 'tools/test-scan.ps1') 2>&1 | Out-String)
    if ($LASTEXITCODE -eq 0 -and $mutOut -match 'PASS:') { Write-Check 'PASS' 'Scan mutation test (planted values)' }
    else { Write-Check 'FAIL' 'Scan mutation test (planted values)' @(($mutOut -split "`r?`n") | Where-Object { $_ -match '\S' }) }
  }
}

# 7. Every skill folder has a SKILL.md with a matching name and a description
function Get-SkillFrontmatter {
  # Reads the YAML frontmatter of a SKILL.md. Returns Ok, Error, Name, Description.
  param([string]$File)
  $text = (Read-Utf8 $File).TrimStart([char]0xFEFF)
  $lines = $text -split "`r?`n"
  $r = @{ Ok = $false; Error = ''; Name = ''; Description = '' }
  if ($lines.Count -lt 2 -or $lines[0].TrimEnd() -ne '---') { $r.Error = 'no frontmatter (first line is not ---)'; return $r }
  $end = -1
  for ($i = 1; $i -lt $lines.Count; $i++) { if ($lines[$i].TrimEnd() -eq '---') { $end = $i; break } }
  if ($end -lt 0) { $r.Error = 'frontmatter is not closed with ---'; return $r }
  for ($i = 1; $i -lt $end; $i++) {
    $line = $lines[$i]
    if ($line -match '^name:\s*(.*?)\s*$') {
      $r.Name = ($Matches[1] -replace '^([''"])(.*)\1$', '$2')
    }
    elseif ($line -match '^description:\s*(.*?)\s*$') {
      $val = $Matches[1]
      if ($val -eq '' -or $val -match '^[>|][+-]?$') {
        # Folded or literal block (or a plain value continued on indented lines): join the indented lines.
        $parts = @()
        for ($j = $i + 1; $j -lt $end -and $lines[$j] -match '^\s'; $j++) { if ($lines[$j].Trim() -ne '') { $parts += $lines[$j].Trim() } }
        $val = $parts -join ' '
      }
      else { $val = ($val -replace '^([''"])(.*)\1$', '$2') }
      $r.Description = $val
    }
  }
  $r.Ok = $true
  return $r
}

$skillsDir = Get-RepoPath 'shared/skills'
$skillFolders = @()
if (Test-Path -LiteralPath $skillsDir -PathType Container) { $skillFolders = @(Get-ChildItem -LiteralPath $skillsDir -Directory) }

if (Test-Wanted 7) {
  if ($skillFolders.Count -eq 0) { Write-Check 'SKIP' 'Skill folders have a valid SKILL.md' @('no folders under shared/skills') }
  else {
    $skillProblems = @()
    foreach ($d in $skillFolders) {
      $sf = Join-Path $d.FullName 'SKILL.md'
      if (-not (Test-Path -LiteralPath $sf -PathType Leaf)) { $skillProblems += ('{0}: no SKILL.md' -f $d.Name); continue }
      $fm = Get-SkillFrontmatter -File $sf
      if (-not $fm.Ok) { $skillProblems += ('{0}: {1}' -f $d.Name, $fm.Error); continue }
      if ($fm.Name -ne $d.Name) { $skillProblems += ("{0}: name '{1}' does not match the folder name" -f $d.Name, $fm.Name) }
      if ([string]::IsNullOrWhiteSpace($fm.Description)) { $skillProblems += ('{0}: description is missing or empty' -f $d.Name) }
    }
    Write-Check ($(if ($skillProblems.Count) { 'FAIL' } else { 'PASS' })) ('Skill folders have a valid SKILL.md ({0} folders)' -f $skillFolders.Count) $skillProblems
  }
}

$readmePath = Get-RepoPath 'README.md'
$readmeExists = Test-Path -LiteralPath $readmePath -PathType Leaf
$readme = ''
if ($readmeExists) { $readme = Read-Utf8 $readmePath }

# True when the README names $name inside one backtick span or as a link target. A bare word elsewhere in the text, or text
# between two spans on one line, does not count.
function Test-Indexed([string]$text, [string]$name) {
  $q = [regex]::Escape($name)
  $edge = '(?<![A-Za-z0-9_.\-])' + $q
  if (-not $name.EndsWith('/')) { $edge += '(?![A-Za-z0-9_\-])' }
  foreach ($span in [regex]::Matches($text, '`[^`\r\n]*`')) { if ([regex]::IsMatch($span.Value, $edge)) { return $true } }
  return [regex]::IsMatch($text, '\]\([^)\s]*' + $edge + '[^)\s]*\)')
}

# 8. README names every skill folder, doc, template, example, tool and top-level folder
if (Test-Wanted 8) {
  if (-not $publicLayout) { Write-Check 'SKIP' 'README names every skill, file and folder' $layoutSkip }
  elseif (-not $readmeExists) { Write-Check 'SKIP' 'README names every skill, file and folder' @('README.md is missing') }
  else {
    $unmentioned = @()
    foreach ($d in $skillFolders) {
      if (-not (Test-Indexed $readme $d.Name)) { $unmentioned += ('README.md does not name skill folder {0}' -f $d.Name) }
    }
    $listed = 0
    foreach ($sub in @('templates', 'docs', 'examples')) {
      $dir = Get-RepoPath $sub
      if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
      foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -Recurse)) {
        $listed++
        $inner = $f.FullName.Substring($dir.Length + 1).Replace('\', '/')
        $named = (Test-Indexed $readme $inner) -or (($f.Name -ne 'README.md') -and (Test-Indexed $readme $f.Name))
        if (-not $named) { $unmentioned += ('README.md does not name {0}/{1}' -f $sub, $inner) }
      }
    }
    foreach ($sub in @('tools', '.githooks')) {
      $dir = Get-RepoPath $sub
      if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
      $pattern = if ($sub -eq 'tools') { '*.ps1' } else { '*' }
      foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -Filter $pattern)) {
        $listed++
        if (-not (Test-Indexed $readme $f.Name)) { $unmentioned += ('README.md does not name {0}/{1}' -f $sub, $f.Name) }
      }
    }
    $folders = @()
    if ($null -ne $candidates) { $folders = @($candidates | Where-Object { $_.Contains('/') } | ForEach-Object { $_.Substring(0, $_.IndexOf('/')) } | Sort-Object -Unique) }
    foreach ($f in $folders) {
      $listed++
      if (-not (Test-Indexed $readme ($f + '/'))) { $unmentioned += ('README.md does not name top-level folder {0}/' -f $f) }
    }
    Write-Check ($(if ($unmentioned.Count) { 'FAIL' } else { 'PASS' })) ('README names every skill, file and folder ({0} skills, {1} other entries)' -f $skillFolders.Count, $listed) $unmentioned
  }
}

# 9. Counts stated in README.md match the disk
if (Test-Wanted 9) {
  if (-not $publicLayout) { Write-Check 'SKIP' 'Counts stated in README match the disk' $layoutSkip }
  elseif (-not $readmeExists) { Write-Check 'SKIP' 'Counts stated in README match the disk' @('README.md is missing') }
  else {
    $tplDir = Get-RepoPath 'templates'
    $tplCount = 0
    if (Test-Path -LiteralPath $tplDir -PathType Container) { $tplCount = @(Get-ChildItem -LiteralPath $tplDir -File -Recurse).Count }
    $phrases = @([regex]::Matches($readme, '(?i)\b(\d+)\s+(shared\s+skills?|skills?|templates?)\b'))
    if ($phrases.Count -eq 0) { Write-Check 'FAIL' 'Counts stated in README match the disk' @('README.md states no "N shared skills", "N skills" or "N templates" count; the check needs one to compare, so rewording must not remove it') }
    else {
      $wrong = @()
      foreach ($m in $phrases) {
        $stated = [int]$m.Groups[1].Value
        $kind = $m.Groups[2].Value.ToLower()
        $actual = if ($kind -like '*skill*') { $skillFolders.Count } else { $tplCount }
        if ($stated -ne $actual) { $wrong += ('README says "{0}", disk has {1}' -f $m.Value, $actual) }
      }
      Write-Check ($(if ($wrong.Count) { 'FAIL' } else { 'PASS' })) ('Counts stated in README match the disk ({0} stated)' -f $phrases.Count) $wrong
    }
  }
}

# 10. The template checker works: it finds markers in the shipped (blank) templates, none in a clean file.
#     The shipped templates are blanks, so they SHOULD still contain <<FILL ...>> markers. Finding at
#     least one proves the checker can go red; a clean temp file proves it can also go green.
if (Test-Wanted 10) {
  $checker = Get-RepoPath 'tools/check-templates.ps1'
  if (-not $publicLayout) { Write-Check 'SKIP' 'Template checker finds markers and clears a clean file' $layoutSkip }
  elseif (-not (Test-Path -LiteralPath $checker -PathType Leaf)) { Write-Check 'SKIP' 'Template checker finds markers and clears a clean file' @('tools/check-templates.ps1 is missing') }
  elseif (-not (Test-Path -LiteralPath (Get-RepoPath 'templates') -PathType Container)) { Write-Check 'SKIP' 'Template checker finds markers and clears a clean file' @('templates/ is missing') }
  else {
    $problems = @()
    $out1 = (& $PsExe -NoProfile -File $checker -Path (Get-RepoPath 'templates') 2>&1 | Out-String)
    $code1 = $LASTEXITCODE
    if ($code1 -ne 1) { $problems += ('against templates/ it exited {0}, expected 1' -f $code1) }
    if ($out1 -notmatch '(?m)^([1-9]\d*) markers? in ') { $problems += 'against templates/ it did not report at least one marker' }
    $clean = Join-Path ([IO.Path]::GetTempPath()) ('playbook-clean-' + [guid]::NewGuid().ToString('N') + '.md')
    try {
      [IO.File]::WriteAllText($clean, "# A file with no markers`nNothing to fill here.`n", $utf8)
      $out2 = (& $PsExe -NoProfile -File $checker -Path $clean 2>&1 | Out-String)
      $code2 = $LASTEXITCODE
      if ($code2 -ne 0) { $problems += ('against a marker-free file it exited {0}, expected 0' -f $code2) }
      if ($out2 -notmatch '(?m)^0 markers in ') { $problems += 'against a marker-free file it did not report "0 markers"' }
    }
    finally { Remove-Item -LiteralPath $clean -Force -ErrorAction SilentlyContinue }
    Write-Check ($(if ($problems.Count) { 'FAIL' } else { 'PASS' })) 'Template checker finds markers and clears a clean file' $problems
  }
}

# 11. Engine tests, when the file exists (absent means SKIP, not PASS)
if (Test-Wanted 11) {
  $engineTest = Get-RepoPath 'tools/test-engine.ps1'
  if (-not $publicLayout) { Write-Check 'SKIP' 'Engine tests (tools/test-engine.ps1)' $layoutSkip }
  elseif (-not (Test-Path -LiteralPath $engineTest -PathType Leaf)) { Write-Check 'SKIP' 'Engine tests (tools/test-engine.ps1)' @('tools/test-engine.ps1 does not exist yet') }
  else {
    $engOut = (& $PsExe -NoProfile -File $engineTest 2>&1 | Out-String)
    $engCode = $LASTEXITCODE
    if ($engCode -eq 0) { Write-Check 'PASS' 'Engine tests (tools/test-engine.ps1)' }
    else { Write-Check 'FAIL' 'Engine tests (tools/test-engine.ps1)' (@('exit code ' + $engCode) + @(($engOut -split "`r?`n") | Where-Object { $_ -match '\S' } | Select-Object -Last 15)) }
  }
}

# 12. No real Windows user-profile path in a documentation file. Values are never printed, only file and line.
if (Test-Wanted 12) {
  if (-not $publicLayout) { Write-Check 'SKIP' 'No real user-profile path in documentation' $layoutSkip }
  elseif ($null -eq $candidates) { Write-NoListCheck 'No real user-profile path in documentation' $gitCandidates }
  else {
    $docFiles = @($candidates | Where-Object { $_ -match '\.(md|txt|json|ya?ml)$' -or $_ -like 'templates/*' })
    $profilePath = New-Object Text.RegularExpressions.Regex('(?<![A-Za-z0-9])(?:[A-Za-z]:|/mnt/[a-z]|/[a-z])[\\/]+Users[\\/]+([^\\/\s"''|*?`]+)', 'IgnoreCase')
    $placeholder = '^(<.*|%.*|\$.*|\{.*|you|yourname|your-name|username|user|name|me|example)$'
    $realPaths = @()
    foreach ($rel in $docFiles) {
      $path = Get-RepoPath $rel
      if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $realPaths += ('listed by git but not found on disk: ' + $rel); continue }
      $n = 0
      foreach ($line in [IO.File]::ReadLines($path)) {
        $n++
        foreach ($m in $profilePath.Matches($line)) {
          if ($m.Groups[1].Value -notmatch $placeholder) { $realPaths += ('user-profile path: {0}:{1}' -f $rel, $n) }
        }
      }
    }
    Write-Check ($(if ($realPaths.Count) { 'FAIL' } else { 'PASS' })) ('No real user-profile path in documentation ({0} files)' -f $docFiles.Count) $realPaths
  }
}

Write-Host ''
Write-Host ('Passed {0}, failed {1}, skipped {2} (skipped is not a pass).' -f $script:Passed, $script:Failed, $script:Skipped)
if ($script:Failed -gt 0) { exit 1 }
exit 0
