<#
.SYNOPSIS
  Mutation test for the scan in tools/playbook.ps1. Exits non-zero on any mismatch.

.DESCRIPTION
  Copies the repository (without .git) to a temporary folder, writes known values into one
  folder there, runs the scan on the copy, and checks each file against what it should report:
  a planted secret or identifier must be reported with its rule name, and a clean line must not
  be reported. A check that cannot go red is not evidence, so this script fails when the scan
  misses a planted value or flags a clean one. The planted values are built from pieces, so this
  file itself contains no value the scan would match.

  Every named rule has a planted case, and the deliberate exclusions (sample domains, private and multicast
  ranges, placeholders in an Authorization header, allow-list entries) have clean cases. A second part turns the
  copy into a throwaway git repo and checks that `scan -Staged` (what the commit hook runs) reads the staged
  content, not the working tree.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$PsExe = (Get-Process -Id $PID).Path   # the PowerShell that runs this file (Windows PowerShell or pwsh)
$repo = Split-Path -Parent $PSScriptRoot
$tmp  = Join-Path ([IO.Path]::GetTempPath()) ('playbook-scan-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null

# Expect = rule names that must all be reported for the file ('' or empty: the file must be clean).
# Not = rule names that must not be reported. Allow = lines appended to tools/scan-allow.txt in the copy.
$tok = 'ghp_' + ('Q' * 36)
$cases = @(
  @{ File = 'p1-token.md';        Text = ('token ' + $tok);                                            Expect = 'github-token' },
  @{ File = 'p2-public-ip.md';    Text = ('host ' + '8.8.8' + '.8 is up');                             Expect = 'ip-address' },
  @{ File = 'p3-email.md';        Text = ('contact jane.doe' + '@acme-corp.io');                       Expect = 'email-address' },
  @{ File = 'p4-subscription.md'; Text = ('path /subscr' + 'iptions/12345678-1234-' + '1234-1234-123456789abc/x'); Expect = 'azure-subscription' },
  @{ File = 'p5-tenant.json';     Text = ('{ "tenantId": "12345678-1234-' + '1234-1234-123456789abc" }'); Expect = 'azure-tenant' },
  @{ File = 'p6-private-key.md';  Text = ('-----BEGIN ' + 'RSA PRIVATE KEY-----');                      Expect = 'private-key' },
  @{ File = 'p7-openai-key.md';   Text = ('key sk' + '-' + ('A' * 24));                                Expect = 'openai-style-key' },
  @{ File = 'p8-aws-key.md';      Text = ('id AK' + 'IA' + 'ABCDEFGHIJKLMNOP');                        Expect = 'aws-access-key' },
  @{ File = 'p9-slack.md';        Text = ('hook xo' + 'xb-' + '1234567890-abcdefghij');                Expect = 'slack-token' },
  @{ File = 'p10-google-key.md';  Text = ('key AI' + 'za' + ('B' * 35));                               Expect = 'google-api-key' },
  @{ File = 'p11-chat-bot.md';    Text = ('bot ' + '1234567890' + ':' + ('C' * 35));                   Expect = 'chat-bot-token' },
  @{ File = 'p12-jwt.md';         Text = ('jwt ey' + 'J' + ('a' * 12) + '.ey' + 'J' + ('b' * 12) + '.sig'); Expect = 'jwt' },
  @{ File = 'p13-bearer.md';      Text = ('Authorization: Bear' + 'er ' + ('Z' * 24));                 Expect = 'bearer-token' },
  @{ File = 'p14-storage-key.md'; Text = ('Account' + 'Key' + '=' + ('A' * 24) + '==');                Expect = 'azure-storage' },
  @{ File = 'p15-secret-assign.md'; Text = ('pass' + 'word = "' + ('x' * 20) + '"');                   Expect = 'secret-assign' },
  @{ File = 'p16-sas.md';         Text = ('https://store.blob.core.windows.net/c/b?sv=2023-01-03&si' + 'g=' + ('A1b2' * 6) + '%3D'); Expect = 'sas-signature' },
  @{ File = 'p17-ip-below-multicast.md'; Text = ('host ' + '223.1' + '.2.3');                          Expect = 'ip-address' },
  @{ File = 'p18-ip-reserved.md'; Text = ('host ' + '240.1' + '.2.3');                                 Expect = 'ip-address' },
  @{ File = 'n1-version.md';      Text = 'Version 1.2.3.4 released';                                    Expect = '' },
  @{ File = 'n2-wire-server.md';  Text = 'wireserver 168.63.129.16 agent';                             Expect = '' },
  @{ File = 'n3-doc-range.md';    Text = 'example address 203.0.113.5';                                Expect = '' },
  @{ File = 'n4-clean.md';        Text = 'clean line only';                                            Expect = '' },
  @{ File = 'n5-noreply.md';      Text = 'mail noreply@anthropic.com for help';                        Expect = '' },
  @{ File = 'n6-git-remote.md';   Text = 'remote git@github.com:org/repo.git';                         Expect = '' },
  @{ File = 'n7-example-domain.md'; Text = 'write to user@example.com';                                Expect = '' },
  @{ File = 'n8-private-ranges.md'; Text = 'lan 10.1.2.3 192.168.1.1 172.16.5.4 100.64.0.1 127.0.0.1 169.254.1.1'; Expect = '' },
  @{ File = 'n9-multicast.md';    Text = 'mdns 224.0.0.251 ssdp 239.255.255.250 and the 0.1.2.3 form'; Expect = '' },
  @{ File = 'n10-bearer-placeholder.md'; Text = 'Authorization: Bearer ${TOKEN_VALUE_PLACEHOLDER_X}';   Expect = '' },
  @{ File = 'n11-short-sig.md';   Text = 'https://host/path?sig=abc';                                  Expect = '' },
  @{ File = 'a1-allowed.md';      Text = ('token ' + $tok);                       Expect = '';
     Allow = 'mutation-probe/a1-allowed.md|github-token' },
  @{ File = 'a2-reason.md';       Text = ('token ' + $tok);                       Expect = '';
     Allow = 'mutation-probe/a2-reason.md|github-token|reviewed example value' },
  @{ File = 'a3-partial.md';      Text = ('token ' + $tok + "`n" + 'host ' + '8.8.8' + '.8 is up'); Expect = 'ip-address'; Not = 'github-token';
     Allow = 'mutation-probe/a3-partial.md|github-token|only the token is approved' },
  @{ File = 'a4-other-file.md';   Text = ('token ' + $tok);                       Expect = 'github-token';
     Allow = 'mutation-probe/not-this-file.md|github-token|names another file' },
  @{ File = 'a5-pipe-in-reason.md'; Text = ('token ' + $tok);                     Expect = '';
     Allow = 'mutation-probe/a5-pipe-in-reason.md|github-token|reason with | a pipe in it' },
  @{ File = 'a6-spaced.md';       Text = ('token ' + $tok);                       Expect = '';
     Allow = '  mutation-probe/a6-spaced.md | github-token | spaces around the fields  ' }
)

try {
  Get-ChildItem -LiteralPath $repo -Force | Where-Object { $_.Name -ne '.git' } | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $tmp -Recurse -Force
  }
  $folder = 'mutation-probe'
  New-Item -ItemType Directory -Path (Join-Path $tmp $folder) | Out-Null
  foreach ($c in $cases) {
    [IO.File]::WriteAllText((Join-Path $tmp (Join-Path $folder $c.File)), ($c.Text + "`n"), (New-Object Text.UTF8Encoding($false)))
  }
  $allowLines = @($cases | Where-Object { $_.ContainsKey('Allow') } | ForEach-Object { $_.Allow })
  [IO.File]::AppendAllText((Join-Path $tmp 'tools/scan-allow.txt'), ("`n" + ($allowLines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))

  # Every rule named in the engine must have a planted case, so a new rule cannot ship untested.
  $engineText = [IO.File]::ReadAllText((Join-Path $repo 'tools/playbook.ps1'))
  $block = [regex]::Match($engineText, '(?s)\$Patterns = \[ordered\]@\{(.*?)\r?\n\}')
  $ruleNames = @([regex]::Matches($block.Groups[1].Value, "(?m)^\s+'([a-z-]+)'\s+=") | ForEach-Object { $_.Groups[1].Value })
  $planted = @($cases | ForEach-Object { @($_.Expect) } | Where-Object { $_ })
  $unplanted = @($ruleNames | Where-Object { $planted -notcontains $_ })
  if ($ruleNames.Count -lt 15) { Write-Host ('FAIL: found only {0} rule names in the engine, the rule list was not read' -f $ruleNames.Count); exit 1 }
  if ($unplanted.Count) { Write-Host ('FAIL: no planted case for rule(s): ' + ($unplanted -join ', ')); exit 1 }

  $out = (& $PsExe -NoProfile -File (Join-Path $tmp 'tools/playbook.ps1') scan 2>&1 | Out-String)
  if ($out -notmatch 'SCAN FAILED|Scan: clean') { Write-Host 'FAIL: the scan produced no verdict'; exit 1 }

  # Hit lines look like: mutation-probe/p1-token.md:1:github-token. A file can carry several rules.
  $hits = @{}
  foreach ($m in [regex]::Matches($out, '(?m)^\s+(\S+):(\d+):([a-z-]+)\s*$')) {
    $label = $m.Groups[1].Value
    if (-not $hits.ContainsKey($label)) { $hits[$label] = @() }
    $hits[$label] += $m.Groups[3].Value
  }

  # A planted file passes when its expected rule is reported. A clean file passes only when nothing is reported.
  $failures = @()
  foreach ($c in $cases) {
    $label = "$folder/$($c.File)"
    $got = @(if ($hits.ContainsKey($label)) { $hits[$label] } else { @() })
    $want = @(@($c.Expect) | Where-Object { $_ })
    $not = @(if ($c.ContainsKey('Not')) { @($c.Not) } else { @() })
    if ($want.Count -eq 0) {
      if ($got.Count) { $failures += ('{0}: expected clean, got [{1}]' -f $label, ($got -join ', ')) }
    }
    else {
      foreach ($w in $want) { if ($got -notcontains $w) { $failures += ('{0}: expected [{1}], got [{2}]' -f $label, $w, ($got -join ', ')) } }
    }
    foreach ($n in $not) { if ($got -contains $n) { $failures += ('{0}: [{1}] must not be reported, got [{2}]' -f $label, $n, ($got -join ', ')) } }
  }

  # Staged scan. The copy becomes a throwaway git repo; only the probe files below are ever staged.
  $utf8 = New-Object Text.UTF8Encoding($false)
  $sf = 'staged-probe'
  New-Item -ItemType Directory -Path (Join-Path $tmp $sf) | Out-Null
  function Set-Probe([string]$name, [string]$text) { [IO.File]::WriteAllText((Join-Path $tmp "$sf/$name"), ($text + "`n"), $utf8) }
  function Invoke-GitQuiet {
    $ErrorActionPreference = 'Continue'
    & git -C $tmp @args 2>&1 | Out-Null
  }
  function Get-ScanRun([string[]]$ScanArgs) {
    $ErrorActionPreference = 'Continue'
    $o = (& $PsExe -NoProfile -File (Join-Path $tmp 'tools/playbook.ps1') scan @ScanArgs 2>&1 | Out-String)
    $h = @(foreach ($m in [regex]::Matches($o, '(?m)^\s+(\S+):(\d+):([a-z-]+)\s*$')) { $m.Groups[1].Value + ':' + $m.Groups[3].Value })
    return @{ Code = $LASTEXITCODE; Out = $o; Hits = $h }
  }
  Invoke-GitQuiet init -q
  $r = Get-ScanRun @('-Staged')
  if (($r.Code -ne 0) -or ($r.Out -notmatch '0 staged file')) { $failures += ('staged scan with nothing staged: expected exit 0 and "0 staged file", got exit {0}' -f $r.Code) }

  Set-Probe 's1-secret-then-cleaned.md' ('token ' + $tok)
  Set-Probe 's2-clean-then-secret.md' 'nothing here'
  Set-Probe 's3-secret-then-deleted.md' ('token ' + $tok)
  Set-Probe 's4-allowed.md' ('token ' + $tok)
  [IO.File]::AppendAllText((Join-Path $tmp 'tools/scan-allow.txt'), ("`n$sf/s4-allowed.md|github-token|reviewed`n"), $utf8)
  Invoke-GitQuiet add -- $sf
  Set-Probe 's1-secret-then-cleaned.md' 'cleaned after staging'
  Set-Probe 's2-clean-then-secret.md' ('token ' + $tok)
  Remove-Item -LiteralPath (Join-Path $tmp "$sf/s3-secret-then-deleted.md") -Force

  $st = Get-ScanRun @('-Staged')
  $wt = Get-ScanRun @()
  if ($st.Code -ne 1) { $failures += ('staged scan: expected exit 1 with a secret staged, got {0}' -f $st.Code) }
  if ($st.Hits -notcontains "$sf/s1-secret-then-cleaned.md:github-token") { $failures += 'staged scan: a secret staged and then edited out of the file was not reported' }
  if ($st.Hits -notcontains "$sf/s3-secret-then-deleted.md:github-token") { $failures += 'staged scan: a secret staged and then deleted from the tree was not reported' }
  if ($st.Hits -contains "$sf/s2-clean-then-secret.md:github-token") { $failures += 'staged scan: an unstaged edit was reported, so it read the working tree' }
  if ($st.Hits -contains "$sf/s4-allowed.md:github-token") { $failures += 'staged scan: an allow-listed staged value was reported' }
  # Control: the plain scan reads the working tree and sees the opposite.
  if ($wt.Hits -contains "$sf/s1-secret-then-cleaned.md:github-token") { $failures += 'control: the plain scan reported the cleaned file, so the staged case proves nothing' }
  if ($wt.Hits -notcontains "$sf/s2-clean-then-secret.md:github-token") { $failures += 'control: the plain scan missed the unstaged secret, so the staged case proves nothing' }

  $hook = [IO.File]::ReadAllText((Join-Path $tmp '.githooks/pre-commit'))
  if ($hook -notmatch 'playbook\.ps1" scan -Staged') { $failures += 'the pre-commit hook does not run "scan -Staged"' }
  $sh = Get-Command sh -ErrorAction SilentlyContinue
  if ($sh) {
    Invoke-GitQuiet reset -q
    Set-Probe 's5-hook.md' ('token ' + $tok)
    Invoke-GitQuiet add -- "$sf/s5-hook.md"
    Push-Location $tmp
    try {
      & $sh.Source (Join-Path $tmp '.githooks/pre-commit') 2>&1 | Out-Null
      $blockedCode = $LASTEXITCODE
      Set-Probe 's5-hook.md' 'clean now'
      Invoke-GitQuiet add -- "$sf/s5-hook.md"
      & $sh.Source (Join-Path $tmp '.githooks/pre-commit') 2>&1 | Out-Null
      $cleanCode = $LASTEXITCODE
    }
    finally { Pop-Location }
    if ($blockedCode -eq 0) { $failures += 'hook run: a staged secret did not stop the hook (exit 0)' }
    if ($cleanCode -ne 0) { $failures += ('hook run: the clean staged file did not pass the hook (exit {0})' -f $cleanCode) }
  }
  else { Write-Host 'NOTE: sh is not on PATH, so the hook script itself was not run (its text was checked)' }

  if ($failures.Count) {
    Write-Host ('FAIL: {0} of {1} planted cases did not match' -f $failures.Count, $cases.Count) -ForegroundColor Red
    $failures | ForEach-Object { Write-Host "  $_" }
    exit 1
  }
  Write-Host ('PASS: {0} of {0} planted cases matched' -f $cases.Count) -ForegroundColor Green
  exit 0
}
finally {
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
