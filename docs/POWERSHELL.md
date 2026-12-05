# PowerShell traps

Rules for PowerShell scripts that read, write or check files and call other tools. Each rule says what
to do and how the trap shows itself. Check a rule on your own PowerShell version before you rely on it:
Windows PowerShell 5.1 and PowerShell 7 differ in places, and the notes name the ones that matter here.

1. **Read file text with .NET, not `Get-Content -Raw`, when the text goes into JSON or a request body.**
   `Get-Content` attaches note properties such as `PSPath` to the string. On some versions
   `ConvertTo-Json` then writes an object with path metadata instead of the text. Use
   `[System.IO.File]::ReadAllText(<absolute path>, <encoding>)`. Check: print the JSON once before you send it.

2. **Give .NET file methods absolute paths.** `Set-Location` moves the PowerShell location, not the
   working directory of the process, and `ReadAllText`, `WriteAllText` and `Exists` resolve a relative path
   against the process directory. Symptom: a script reports clean results for files it never opened, or a
   write lands in the wrong folder. A write whose content variable is `$null` creates an empty file.
   Build paths with `Join-Path (Get-Location).ProviderPath <name>`.

3. **Count attempts, not only failures.** A non-terminating error does not enter `catch`, so a counter
   that changes only inside `catch` stays 0 while every iteration failed. Count attempts, successes and
   failures, print all three, and check that they add up.

4. **Do not hide the error stream on a call whose empty result you will trust.** `-ErrorAction
   SilentlyContinue` and `2>$null` turn a 403 or a missing permission into an empty list. Capture the
   errors, check the result of the call, and treat "empty" as "unknown" until the same call has returned
   a case you know has content.

5. **Write UTF-8 without a byte order mark.** Build the encoder with
   `New-Object System.Text.UTF8Encoding($false)` and pass it to `WriteAllText`.
   `[System.Text.Encoding]::UTF8` carries a BOM preamble. In Windows PowerShell 5.1, `Set-Content -Encoding
   UTF8` and `Out-File -Encoding UTF8` also write one. PowerShell 7 writes no BOM by default; still name
   the encoding. A BOM is invisible when you read the file as text, because reading strips it. Read the bytes:
   the first three are EF BB BF.

6. **Find non-ASCII with `[^\x00-\x7F]`, never a hand-listed set of characters.** A list names the characters
   you thought of and misses the rest. For a gate over a whole repo, read bytes (see below).

7. **Pass multi-line or special-character payloads to a command-line tool as a file.** Quoting, here-strings
   and line endings differ between shells and versions. Write the payload file with rule 5, then pass its path.

## Why the health check reads bytes

The repo check for ASCII and for a BOM reads raw bytes and looks for values above 0x7F and for EF BB BF.
It does not match characters in decoded text, for two reasons. A character class listed by hand can miss
whole ranges. And reading a file as text strips a leading BOM, so a text-based check cannot see one.
Do not simplify the check into a text match, and keep a test that plants a dirty file so the check can go
red.
