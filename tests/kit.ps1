<#
    tests/kit.ps1: puts WowTestKit at the commit tests/kit.pin names into the
    local cache and returns its folder. Dot-source it from tests/run.ps1.
    Copied from WowTestKit's bootstrap/kit.ps1: never edit a consumer's copy;
    change the kit's and copy it again.

    The cache is %LOCALAPPDATA%\WowTestKit\<sha>, outside the repo. A valid
    cache (HEAD is the pin) is used as it is, offline too; otherwise it is
    fetched (git, depth 1) and checked to BE the pinned commit, under
    <sha>.lock beside it: a second process filling the same sha waits, then
    uses what the first filled.
    -KitDev uses the sibling ..\WowTestKit working copy instead (or
    $env:WOWTESTKIT_DEV), and says so: for testing a kit change.
    $env:WOWTESTKIT_PIN, when set, names the pin file read instead of
    tests/kit.pin (tests/kit.lua reads it too), and says so: -Compare sets it.

    Run directly, it compares two pins (a pin bump, WowTestKit's
    docs/ADOPTING.md section 3):

        pwsh tests/kit.ps1 -Compare HEAD                 # the pin HEAD committed
        pwsh tests/kit.ps1 -Compare <old kit sha>        # this pin, another sha=
        pwsh tests/kit.ps1 -Compare main -Snapshot <script.lua> [-Lua <lua.exe>]

    It runs tests/run.ps1 with the old pin, then with tests/kit.pin as it was
    when it started, each fixed in a file of its own that $env:WOWTESTKIT_PIN
    names, and prints the test files whose result line differs, then whether the load
    snapshot (the -Snapshot script's output) is identical. -Compare <commit of
    this repo> takes that commit's whole tests/kit.pin (sha, build, api); a
    40-hex sha that is no commit here replaces only sha=. tests/kit.pin is
    never written (#137): nothing reads it during a side, and it refuses to
    start while tests/kit.lua is a copy from before WOWTESTKIT_PIN, which
    would. A change to tests/kit.pin while it runs (any bytes, the old pin's
    too) is left as it is, the pin as it was is saved in the logs, and the
    comparison stops (exit 2), even if the change was put back meanwhile. A tests/kit.pin.compare-lock or
    .compare-backup left by an older kit.ps1, which swapped the pin, makes it
    refuse and say what to do. Each side's full output
    is kept in a WowTestKit-compare-<time>-<pid> folder in %TEMP%. Exit 0: nothing
    differs and every run passed; 1: something differs, or a run failed (its
    identical lines prove nothing); 2: the comparison could not run.
#>

# A pin's name=value pairs. A trailing " # comment" is dropped; the last line
# for a name counts.
function ConvertFrom-WowTestKitPin {
    param([string[]]$Lines)
    $pin = @{}
    $Lines | ForEach-Object {
        $line = $_ -replace '\s+#.*$', ''
        if ($line -match '^\s*(\w+)\s*=\s*(.*?)\s*$') { $pin[$Matches[1]] = $Matches[2] }
    }
    return $pin
}

function Get-WowTestKit {
    param([Parameter(Mandatory)][string]$RepoRoot, [switch]$KitDev)

    # $env:WOWTESTKIT_PIN, when set, is the pin file read instead: -Compare
    # fixes each side's pin in a file of its own, so a change to tests/kit.pin
    # during a run can't make a side run another kit (#123).
    $pinFile, $pinName = (Join-Path $RepoRoot "tests/kit.pin"), "tests\kit.pin"
    if ($env:WOWTESTKIT_PIN) { $pinFile = $pinName = $env:WOWTESTKIT_PIN }
    $pin = ConvertFrom-WowTestKitPin (Get-Content -LiteralPath $pinFile)
    if (-not $pin.sha -or -not $pin.build) { throw "$pinName needs sha= and build=" }
    if ($pin.sha -cnotmatch '^[0-9a-f]{40}$') { throw "$pinName needs a 40-hex sha=" }
    $from = if ($env:WOWTESTKIT_PIN) { " (the pin in $pinName, not tests\kit.pin)" }

    if ($KitDev) {
        $dir = if ($env:WOWTESTKIT_DEV) { $env:WOWTESTKIT_DEV } else { Join-Path (Split-Path -Parent $RepoRoot) "WowTestKit" }
        if (-not (Test-Path (Join-Path $dir "kit.lua"))) { throw "-KitDev: no WowTestKit working copy at $dir" }
        Write-Host "WowTestKit: DEV working copy $dir, NOT the pin $($pin.sha.Substring(0, 7))$from" -ForegroundColor Yellow
    } else {
        $cacheRoot = [IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA "WowTestKit"))
        $dir = [IO.Path]::GetFullPath((Join-Path $cacheRoot $pin.sha))
        if ([IO.Path]::GetDirectoryName($dir) -ne $cacheRoot) { throw "Invalid WowTestKit cache path: $dir" }
        foreach ($path in $cacheRoot, $dir) {
            $item = Get-Item -Force -LiteralPath $path -ErrorAction SilentlyContinue
            if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Refusing a linked WowTestKit cache path: $path"
            }
        }
        $headOf = { if (Test-Path (Join-Path $dir ".git")) { git -C $dir rev-parse HEAD 2>$null } }
        if ((& $headOf) -ne $pin.sha) {
            # Filled under <sha>.lock, held open with no sharing, so two
            # processes (two -Compare, a test run beside one) never fill one
            # folder at once: the second waits, then finds it filled. A valid
            # folder is never replaced, so using one needs no lock; HEAD names
            # the pin only once checkout has written the files.
            New-Item -ItemType Directory -Force $cacheRoot | Out-Null
            $lockFile, $lock, $waited = "$dir.lock", $null, $false
            $deadline = [DateTime]::UtcNow.AddMinutes(5)
            while (-not $lock) {
                try { $lock = [IO.File]::Open($lockFile, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
                catch [IO.IOException] {
                    if ([DateTime]::UtcNow -gt $deadline) { throw "another process has held $lockFile for 5 minutes: is a fetch of WowTestKit $($pin.sha) stuck?" }
                    if (-not $waited) { Write-Host "WowTestKit: waiting for another process filling $dir" -ForegroundColor DarkGray; $waited = $true }
                    Start-Sleep -Milliseconds 200
                }
            }
            try {
                if ((& $headOf) -ne $pin.sha) {
                    # Only this cache folder, named after the pin, is ever replaced.
                    if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction Stop }
                    New-Item -ItemType Directory -Force $dir | Out-Null
                    git -C $dir init --quiet
                    git -C $dir fetch --quiet --depth 1 https://github.com/Spotnick2/WowTestKit.git $pin.sha
                    if ($LASTEXITCODE -ne 0) { throw "could not fetch WowTestKit $($pin.sha) (offline, or not pushed?)" }
                    git -C $dir checkout --quiet FETCH_HEAD
                    $head = (git -C $dir rev-parse HEAD)
                    if ($head -ne $pin.sha) { throw "WowTestKit at $dir is $head, not the pin $($pin.sha)" }
                }
            } finally { $lock.Dispose() }   # the file stays: deleting it would let a third process lock a new one
        }
        Write-Host "WowTestKit: $($pin.sha.Substring(0, 7)), build $($pin.build)$from" -ForegroundColor DarkGray
    }
    $env:WOWTESTKIT = $dir
    return $dir
}

# Each test file's result line in the kit runner's output (scripts/run.ps1):
# "-- test_x.lua " opens a file's output, and the runner's summary closes the
# last one. The result is the file's last non-blank line, as the runner reads
# it, when that is a result line ("<name>: N passed, M failed", a SKIPPED
# line). Otherwise, for a file Lua stopped with an error (its last line is the
# traceback's), it is "error: <message>", from Lua's own "lua: " line, not
# one a test printed. Returns @{ Files = ordered
# name -> line; Summary = line; Ran = the file count the summary gives }.
function Get-WowTestKitResults {
    param([string[]]$Lines)
    $errorRx = '^(.*[\\/])?lua(5\.1)?(\.exe)?: (.+)$'
    $resultRx = '^(.+: [0-9]+ passed, [0-9]+ failed|.+: SKIPPED \(.+\)|SKIPPED: .+)$'
    $summaryRx = '^(All [0-9]+ test files passed|[0-9]+ of [0-9]+ test file\(s\) FAILED|No tests/test_\*\.lua files found)'
    $files = [ordered]@{}
    $summary = $null
    $file = $null
    $body = [Collections.Generic.List[string]]::new()
    $close = {
        if (-not $file) { return }
        $last = $body | Where-Object { $_.Trim() } | Select-Object -Last 1
        $last = if ($last) { $last.Trim() }
        # Lua's own error line starts with the interpreter's path, as the runner
        # passes it (C:\...\lua.exe, /usr/bin/lua5.1): a test's own "lua: ..."
        # print doesn't, and stdout and stderr arrive in no fixed order. Failing
        # that (a bare "lua"), the last "lua: " line.
        $errors = @($body | Where-Object { $_ -cmatch $errorRx })
        $e = $errors | Where-Object { $_ -cmatch '^(.*[\\/]lua|lua5\.1|lua\.exe)' } | Select-Object -Last 1
        if (-not $e) { $e = $errors | Select-Object -Last 1 }
        $files[$file] = if ($last -cmatch $resultRx) { $last }
            elseif ($e) { "error: " + ($e -creplace $errorRx, '$4').Trim() }
            elseif ($last) { $last }
            else { "(no output)" }
    }
    foreach ($line in $Lines) {
        # A file that printed nothing leaves the next "-- test_y.lua " on its line.
        # A name may hold spaces ("test_a b.lua"): it ends at the first ".lua ".
        while ($line -cmatch '^-- (test_.*?\.lua)(?: (.*))?$') {
            $next, $line = $Matches[1], "$($Matches[2])"   # before $close's own -cmatch resets $Matches
            . $close
            $file = $next
            $body.Clear()
        }
        if ($line -cmatch $summaryRx) { . $close; $file = $null; $summary = $line.Trim(); continue }
        if ($file) { $body.Add($line) }
    }
    . $close
    # How many files the runner says it ran, to check none was missed.
    $ran = if ($summary -cmatch '^All ([0-9]+) test files' -or $summary -cmatch '^[0-9]+ of ([0-9]+) test file') { [int]$Matches[1] }
    return @{ Files = $files; Summary = $summary; Ran = $ran }
}

# A comparison's own log folder in $Root: the time, this process's id, and a
# number if that's taken. Created without -Force, so two comparisons never
# share one, even started in the same second (#121).
function New-WowTestKitLogDir {
    param([string]$Stamp = (Get-Date -Format "yyyyMMdd-HHmmss"), [string]$Root = [IO.Path]::GetTempPath())
    for ($n = 1; ; $n++) {
        $dir = Join-Path $Root ("WowTestKit-compare-$Stamp-$PID" + $(if ($n -gt 1) { "-$n" }))
        try { New-Item -ItemType Directory -Path $dir -ErrorAction Stop | Out-Null; return $dir }
        catch { if (-not (Test-Path -LiteralPath $dir)) { throw } }
    }
}

function Compare-WowTestKit {
    param(
        [Parameter(Mandatory)][string]$Compare,
        [string]$Snapshot,
        [string]$Lua,
        [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
    )
    $RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
    # Forward slashes: [IO.File] doesn't read "\" as a separator off Windows.
    $pinPath = Join-Path $RepoRoot "tests/kit.pin"
    $backup = "$pinPath.compare-backup"
    $lockPath = "$pinPath.compare-lock"
    $runPs1 = Join-Path $RepoRoot "tests/run.ps1"
    if (-not (Test-Path -LiteralPath $runPs1)) { Write-Host "no tests\run.ps1 in $RepoRoot" -ForegroundColor Red; return 2 }
    $luaExe = if ($Lua) { $Lua } else { "C:\Program Files (x86)\Lua\5.1\lua.exe" }
    if ($Snapshot) {
        $Snapshot = (Resolve-Path -LiteralPath $Snapshot -ErrorAction SilentlyContinue).Path
        if (-not $Snapshot) { Write-Host "-Snapshot: no such file" -ForegroundColor Red; return 2 }
        if (-not (Get-Command $luaExe -ErrorAction SilentlyContinue)) { Write-Host "Lua 5.1 not found at $luaExe (pass -Lua <path>)" -ForegroundColor Red; return 2 }
    }
    if ($Compare -cmatch '^-') { Write-Host "-Compare takes a commit or a sha, not '$Compare'" -ForegroundColor Red; return 2 }

    # Each side runs on its own pin file, which $env:WOWTESTKIT_PIN names to
    # tests/run.ps1 (Get-WowTestKit), the runner and tests/kit.lua (#123), so
    # tests/kit.pin is never written (#137). A tests/kit.lua from before that
    # reads tests/kit.pin and would run the old side on the new pin's build:
    # its bump copies the new one first. The call to read it, not the name
    # alone, which a comment could hold.
    $kitLua = Join-Path $RepoRoot "tests/kit.lua"
    $readsPin = '^(?!\s*--).*os\.getenv\(\s*["'']WOWTESTKIT_PIN["'']\s*\)'
    if ((Test-Path -LiteralPath $kitLua) -and -not (Select-String -LiteralPath $kitLua -Pattern $readsPin -CaseSensitive -Quiet)) {
        Write-Host "tests\kit.lua is a copy from before -Compare fixed each side's pin: it reads tests\kit.pin, so the old side would run on the new pin. Copy WowTestKit's bootstrap/kit.lua (and kit.ps1) into tests\ first: they're part of the bump." -ForegroundColor Red
        return 2
    }
    $bytesOf = { param($p) if (Test-Path -LiteralPath $p) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) } }
    # An older kit.ps1 (before #137) swapped the old pin into tests/kit.pin for
    # its old run, under a lock (pid= and start=, then "old=<base64> end" once
    # the old pin was in, then "back") and with a backup of the pin. What to
    # do with what it left. $holder: its lock's text,
    # whose "old=<base64> end" line records the old pin once it is in
    # (#123). Only that pin is the earlier run's to undo: a pin that is
    # neither it nor the backup is someone's edit (made during the run, or
    # before the old pin went in), so both are kept for the user to compare.
    $backupAdvice = {
        param($holder)
        if (-not (Test-Path -LiteralPath $backup)) { return "it stopped before it changed tests\kit.pin" }
        $now = & $bytesOf $pinPath
        if ((& $bytesOf $backup) -ceq $now) { return "tests\kit.pin is as it was: delete $backup" }
        # The record counts only as the lock's last line: the "back" line after
        # it (or any part of one) ends the old pin's phase, after which the
        # old pin's bytes in tests\kit.pin are someone's save.
        if ($now -and "$holder" -cmatch '(?m)^old=([A-Za-z0-9+/=]+) end\r?\n?\z' -and $Matches[1] -ceq $now) {
            return "it stopped with its old pin in tests\kit.pin, and $backup holds the pin as it was: move it over tests\kit.pin"
        }
        "tests\kit.pin is neither the pin as it was nor the old pin it wrote, so it was edited meanwhile: keep both. Compare tests\kit.pin with $backup, keep in tests\kit.pin the pin you want, then delete $backup"
    }
    if (Test-Path -LiteralPath $lockPath) {
        # Unreadable: taken as running. Naming no process (no -Compare writes
        # one so, but a hand or another tool might): nothing to check, so
        # whether one runs is the user's to confirm.
        $holder = try {
            $r = [IO.StreamReader]::new([IO.File]::Open($lockPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            try { $r.ReadToEnd() } finally { $r.Dispose() }
        } catch { $null }
        $running, $p, $named = ($null -eq $holder), $null, $false
        if ($holder -cmatch '^pid=([0-9]+) start=([0-9]+)') {
            $named = $true
            $p = Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
            $start = [long]$Matches[2]
            if ($p) { $running = try { [Math]::Abs($p.StartTime.ToUniversalTime().Ticks - $start) -lt 10000000 } catch { $true } }
        }
        if ($running) {
            Write-Host "Another -Compare is running in this repo$(if ($p) { " (process $($p.Id))" }): wait for it to finish, then run again." -ForegroundColor Red
        } elseif (-not $named) {
            Write-Host "$lockPath names no process to check. Make sure no -Compare is running in this repo; if none is, $(& $backupAdvice $holder). Then delete $lockPath and run again." -ForegroundColor Red
        } else {
            Write-Host "An earlier -Compare left $lockPath and is no longer running: $(& $backupAdvice $holder). Then delete $lockPath and run again." -ForegroundColor Red
        }
        return 2
    }
    if (Test-Path -LiteralPath $backup) {
        # Its lock is gone, and with it the record of its old pin.
        Write-Host "$backup is left from an earlier -Compare: $(& $backupAdvice $null). Then run again." -ForegroundColor Red
        return 2
    }
    $newBytes, $logDir, $code = $null, $null, $null
    $b64 = { param($b) if ($b -is [byte[]]) { [Convert]::ToBase64String($b) } }
    # tests/kit.pin no longer holds the pin read at the start: someone changed
    # it. Once seen, it stays seen, so the report below is made even if the
    # pin is put back before its own check.
    $seen = @{ Changed = $false }
    $changed = {
        if ((& $bytesOf $pinPath) -cne (& $b64 $newBytes)) { $seen.Changed = $true }
        $seen.Changed
    }
    # The exit code is decided after the check below, which can find an edit.
    try { $code = . {
        $newBytes = [IO.File]::ReadAllBytes($pinPath)
        # The old pin: a commit of this repo gives its whole tests/kit.pin; a kit
        # sha replaces sha= in the current one. The lines are those bytes, not a
        # second read.
        $reader = [IO.StreamReader]::new([IO.MemoryStream]::new($newBytes), $true)
        $text = try { $reader.ReadToEnd() -replace '\r?\n\z', '' } finally { $reader.Dispose() }
        $newLines = if ($text) { @($text -split '\r?\n') } else { @() }
        $oldLines, $from, $shaForm = $null, $null, $false
        git -C $RepoRoot rev-parse --verify --quiet "$Compare^{commit}" *> $null
        if ($LASTEXITCODE -eq 0) {
            $shown = @(git -C $RepoRoot show "${Compare}:tests/kit.pin" 2>$null)
            if ($LASTEXITCODE -eq 0) { $oldLines, $from = $shown, "${Compare}:tests/kit.pin" }
        }
        if ($null -eq $oldLines) {
            if ($Compare -cnotmatch '^[0-9a-f]{40}$') {
                Write-Host "-Compare takes a commit of this repo with a tests/kit.pin (HEAD, main, ...) or the old kit sha (40 hex): '$Compare' is neither" -ForegroundColor Red
                return 2
            }
            $oldLines = @("sha=$Compare") + @($newLines | Where-Object { $_ -notmatch '^\s*sha\s*=' })
            $from = "tests/kit.pin with sha=$($Compare.Substring(0, 7))"
            $shaForm = $true
        }
        $old = ConvertFrom-WowTestKitPin $oldLines
        $new = ConvertFrom-WowTestKitPin $newLines
        $describe = { param($p) "sha $(if ($p.sha) { $p.sha.Substring(0, [Math]::Min(7, $p.sha.Length)) } else { '?' }), build $($p.build), api $($p.api)" }
        Write-Host "old pin: $(& $describe $old) ($from)"
        Write-Host "new pin: $(& $describe $new) (tests/kit.pin)"
        if ($old.sha -ceq $new.sha -and $old.build -ceq $new.build -and $old.api -ceq $new.api) {
            Write-Host "The two pins are the same: nothing to compare." -ForegroundColor Red
            return 2
        }

        $pwsh = (Get-Process -Id $PID).Path
        $logDir = New-WowTestKitLogDir
        $savedKit, $savedPin = $env:WOWTESTKIT, $env:WOWTESTKIT_PIN
        # One side: tests/run.ps1 as the owner runs it, then the snapshot script
        # against the same kit. Its pin is $bytes, fixed in its own file in the
        # logs, which $env:WOWTESTKIT_PIN names to this process, the runner and
        # Lua (#123): none of them reads tests/kit.pin, so a writer that swaps
        # it and puts it back during the side can't change the kit it runs.
        $runSide = {
            param($name, [byte[]]$bytes)
            Write-Host "-- $name pin: tests\run.ps1" -ForegroundColor Cyan
            $sidePin = Join-Path $logDir "$name-kit.pin"
            [IO.File]::WriteAllBytes($sidePin, $bytes)
            $env:WOWTESTKIT_PIN = $sidePin
            $kit = Get-WowTestKit -RepoRoot $RepoRoot
            $build = (ConvertFrom-WowTestKitPin (Get-Content -LiteralPath $sidePin)).build
            if ($shaForm -and $name -eq 'old' -and -not (Test-Path -LiteralPath (Join-Path $kit "data/forever-$build"))) {
                Write-Host "   the kit at this sha has no data for build ${build}: -Compare <a commit of this repo> takes that commit's build too" -ForegroundColor Yellow
            }
            $runArgs = @('-NoProfile', '-File', $runPs1)
            if ($Lua) { $runArgs += '-Lua', $Lua }
            Push-Location $RepoRoot
            try {
                $out = @(& $pwsh @runArgs 2>&1 | ForEach-Object { "$_" -replace "\x1b\[[0-9;?]*[A-Za-z]", '' })
                $code = $LASTEXITCODE
                $snap, $snapCode = $null, $null
                if ($Snapshot) {
                    $env:WOWTESTKIT = $kit
                    $snap = @(& $luaExe $Snapshot 2>&1 | ForEach-Object { "$_" })
                    $snapCode = $LASTEXITCODE
                    $snap | Set-Content -LiteralPath (Join-Path $logDir "$name-snapshot.txt")
                }
            } finally { Pop-Location }
            $out | Set-Content -LiteralPath (Join-Path $logDir "$name-tests.txt")
            $r = Get-WowTestKitResults $out
            Write-Host "   exit $code, $($r.Files.Count) test files: $($r.Summary)"
            @{ Results = $r; Code = $code; Snapshot = $snap; SnapshotCode = $snapCode }
        }

        # tests/kit.pin stays as it is (#137). A change to it, any bytes (the
        # old pin's too: a revert of the bump), means the pin compared is no
        # longer the one there: checked before each side and after the last,
        # so the comparison stops at the first it sees, and the check below
        # says so. A save of the same bytes changes nothing a side reads.
        $oldBytes = [Text.UTF8Encoding]::new($false).GetBytes(($oldLines -join "`n") + "`n")
        try {
            if (& $changed) { return 2 }
            $oldSide = & $runSide "old" $oldBytes
            if (& $changed) { return 2 }
            $newSide = & $runSide "new" $newBytes
            if (& $changed) { return 2 }
        } finally { $env:WOWTESTKIT, $env:WOWTESTKIT_PIN = $savedKit, $savedPin }

        # The result lines that differ, in the old run's order.
        $o, $n = $oldSide.Results, $newSide.Results
        $names = @($o.Files.Keys) + @($n.Files.Keys | Where-Object { -not $o.Files.Contains($_) })
        $differ = 0
        Write-Host ""
        foreach ($f in $names) {
            $a = if ($o.Files.Contains($f)) { $o.Files[$f] } else { "(not run)" }
            $b = if ($n.Files.Contains($f)) { $n.Files[$f] } else { "(not run)" }
            if ($a -cne $b) {
                $differ++
                Write-Host $f -ForegroundColor Yellow
                Write-Host "  old: $a"
                Write-Host "  new: $b"
            }
        }
        if ($oldSide.Code -ne $newSide.Code -or $o.Summary -cne $n.Summary) {
            $differ++
            Write-Host "summary" -ForegroundColor Yellow
            Write-Host "  old: $($o.Summary) (exit $($oldSide.Code))"
            Write-Host "  new: $($n.Summary) (exit $($newSide.Code))"
        }
        $same = $names.Count - @($names | Where-Object { ($o.Files[$_]) -cne ($n.Files[$_]) }).Count
        $color = if ($differ) { "Yellow" } else { "Green" }
        Write-Host "result lines: $same of $($names.Count) test files identical" -ForegroundColor $color

        if (-not $Snapshot) {
            Write-Host "load snapshot: not compared (pass -Snapshot <script.lua>: docs/ADOPTING.md, section 1)" -ForegroundColor Yellow
        } else {
            $sa, $sb = @($oldSide.Snapshot), @($newSide.Snapshot)
            $sameSnap = $oldSide.SnapshotCode -eq $newSide.SnapshotCode -and $sa.Count -eq $sb.Count
            for ($i = 0; $sameSnap -and $i -lt $sa.Count; $i++) { if ($sa[$i] -cne $sb[$i]) { $sameSnap = $false } }
            if ($sameSnap) {
                Write-Host "load snapshot: identical ($($sa.Count) lines, exit $($newSide.SnapshotCode))" -ForegroundColor Green
            } else {
                $differ++
                Write-Host "load snapshot: DIFFERS (old exit $($oldSide.SnapshotCode), $($sa.Count) lines; new exit $($newSide.SnapshotCode), $($sb.Count) lines)" -ForegroundColor Yellow
                # In order: the lines between the common start and the common end.
                $pre = 0
                while ($pre -lt $sa.Count -and $pre -lt $sb.Count -and $sa[$pre] -ceq $sb[$pre]) { $pre++ }
                $post = 0
                while ($post -lt ($sa.Count - $pre) -and $post -lt ($sb.Count - $pre) -and
                    $sa[$sa.Count - 1 - $post] -ceq $sb[$sb.Count - 1 - $post]) { $post++ }
                if ($pre -lt $sa.Count -or $pre -lt $sb.Count) { Write-Host "  from line $($pre + 1):" }
                foreach ($side in @(@('old', $sa), @('new', $sb))) {
                    $lines = @($side[1] | Select-Object -Skip $pre -First ($side[1].Count - $pre - $post))
                    $lines | Select-Object -First 20 | ForEach-Object { Write-Host "  $($side[0]): $_" }
                    if ($lines.Count -gt 20) { Write-Host "  $($side[0]): ... and $($lines.Count - 20) more" }
                }
            }
        }
        # Identical lines from a run that failed prove nothing about the bump.
        $broken = @()
        foreach ($s in @(@('old', $oldSide), @('new', $newSide))) {
            if ($s[1].Code -ne 0) { $broken += "$($s[0]) tests (exit $($s[1].Code))" }
            if ($Snapshot -and $s[1].SnapshotCode -ne 0) { $broken += "$($s[0]) snapshot (exit $($s[1].SnapshotCode))" }
        # A result the parser missed must not read as "identical".
        $r = $s[1].Results
        if ($null -eq $r.Ran) { $broken += "$($s[0]) tests (no runner summary in the output)" }
        elseif ($r.Files.Count -ne $r.Ran) { $broken += "$($s[0]) tests (read $($r.Files.Count) of the $($r.Ran) files' results)" }
        }
        if ($broken) {
            Write-Host "FAILED: $($broken -join ', '). The comparison means little until both pass: see the full outputs." -ForegroundColor Red
        }
        Write-Host "full outputs: $logDir" -ForegroundColor DarkGray
        if ($differ -or $broken) { return 1 } else { return 0 }
    } } finally {
        # Someone's edit, left as it is. The pin as it was goes to this
        # comparison's logs, so nothing is lost.
        if ($null -ne $newBytes -and (& $changed)) {
            if (-not $logDir) { $logDir = New-WowTestKitLogDir }
            $was = Join-Path $logDir "kit.pin.before"
            [IO.File]::WriteAllBytes($was, $newBytes)
            Write-Host "tests\kit.pin was changed while -Compare ran: it is left as it is, and the comparison stopped. tests\kit.pin as it was before is in $was" -ForegroundColor Red
            $code = 2   # even if both runs finished: what they compared isn't the pin now
        }
    }
    return $code
}

# Run directly (not dot-sourced): the comparison.
if ($MyInvocation.InvocationName -ne '.') {
    if ($args.Count -eq 0) {
        Write-Host "usage: pwsh tests/kit.ps1 -Compare <commit of this repo | old kit sha> [-Snapshot <script.lua>] [-Lua <lua.exe>]"
        exit 2
    }
    try { $code = Compare-WowTestKit @args } catch { Write-Host "-Compare: $_" -ForegroundColor Red; $code = 2 }
    exit $code
}
