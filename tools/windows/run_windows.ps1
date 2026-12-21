# Builds the demo with Igor (from a copy of the project) and runs it: -Mode autotest (default), clicks or shots.
#   powershell -ExecutionPolicy Bypass -File tools\windows\run_windows.ps1 -Work <folder> [-Mode clicks] [-NoBuild]
# The self-test crashes the game for real several times: this starts it again until its log ends. The pretend server must run:
#   python test_server/pretend_sentry.py
param([string]$Work = "$env:TEMP\gmsentry", [string]$Mode = 'autotest', [int]$Seconds = 150, [switch]$NoBuild, [string]$Kind = 'VM')
$ErrorActionPreference = 'Continue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$out = "$Work\out"; $bin = "$Work\bin"
New-Item -ItemType Directory -Force $Work, $out | Out-Null
$rtRoot = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
$rt = (Get-ChildItem $rtRoot -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
if (-not $NoBuild) {
    $uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
    "runtime: $(Split-Path $rt -Leaf)"
    $copy = "$Work\project"
    # a fresh cache every time: a cached build can run old code
    Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", $bin, "$Work\game.zip", $copy -ErrorAction SilentlyContinue
    robocopy "$repo\source\GMSentry_gml" $copy /MIR /XD "$repo\source\GMSentry_gml\extensions\GMSentry\source" /NFL /NDL /NJH /NJS /NP | Out-Null
    New-Item -ItemType Directory -Force $bin | Out-Null
    $who = "--uf=$($uf.FullName)"
    if ($Kind -eq 'YYC') {
        # native code needs the C++ compiler. Its place goes into a user folder of our own; the licence is read where it is
        $vc = Get-ChildItem "$env:ProgramFiles\Microsoft Visual Studio\*\*\Common7\Tools\VsDevCmd.bat", "${env:ProgramFiles(x86)}\Microsoft Visual Studio\*\*\Common7\Tools\VsDevCmd.bat" -ErrorAction SilentlyContinue | Select-Object -Last 1
        if (-not $vc) { 'no Visual Studio with C++ here'; exit 1 }
        $env:VSCMD_START_DIR = '.'   # else Visual Studio's script goes to another folder and Igor's solution isn't found
        New-Item -ItemType Directory -Force "$Work\user" | Out-Null
        [IO.File]::WriteAllText("$Work\user\local_settings.json", (@{ 'machine.Platform Settings.Windows.visual_studio_path' = $vc.FullName } | ConvertTo-Json))
        $who = "--uf=$Work\user", "--lf=$($uf.FullName)\licence.plist"
    }
    Push-Location $Work
    & "$rt\bin\igor\windows\x64\Igor.exe" -j=4 "--project=$copy\GMSentry.yyp" "--rp=$rt" $who "--cache=$Work\cache" "--temp=$Work\temp" "--of=$bin\game.win" "--tf=$Work\game.zip" "-r=$Kind" -- windows PackageZip *> "$out\igor.log"
    Pop-Location
    if (Select-String -Path "$out\igor.log" -Pattern '^Error :|Final Compile\.\.\.Error' -Quiet) { 'GML ERRORS'; Select-String -Path "$out\igor.log" -Pattern 'Error :' | Select-Object -First 30 | ForEach-Object { $_.Line }; exit 1 }
    if (-not (Test-Path "$Work\game.zip")) { 'COMPILE FAILED'; Get-Content "$out\igor.log" -Tail 25; exit 1 }
    'build ok'
    Expand-Archive "$Work\game.zip" -DestinationPath $bin -Force
}
$save = Join-Path $env:LOCALAPPDATA 'GMSentry'
Get-ChildItem $save -Filter '*gmsentry*' -ErrorAction SilentlyContinue | Remove-Item -Force -Recurse
Get-ChildItem $save -Filter 'demo_clicks.txt' -ErrorAction SilentlyContinue | Remove-Item -Force
Get-ChildItem $out -Filter 'run_*' | Remove-Item -Force
# a VM build runs in GameMaker's runner, a YYC build is its own program
$exe = if ($Kind -eq 'VM') { "$rt\windows\x64\Runner.exe" } else { (Get-ChildItem $bin -Filter *.exe | Select-Object -First 1).FullName }
for ($i = 1; $i -le 12; $i++) {
    $game = if ($Kind -eq 'VM') { "-game `"$bin\data.win`" -$Mode" } else { "-$Mode" }
    $p = Start-Process -FilePath $exe -ArgumentList $game -WorkingDirectory $bin -PassThru -RedirectStandardOutput "$out\run_$i.log" -RedirectStandardError "$out\run_err_$i.log"
    $null = $p.Handle   # else PowerShell 5 forgets the exit code
    $end = (Get-Date).AddSeconds($Seconds); $box = 0
    while (-not $p.WaitForExit(1000)) {
        # after a full stack GameMaker's runner shows a message box and waits for a click
        if (Get-Content "$out\run_$i.log" -Tail 3 | Select-String 'CRASH NOW stack' -Quiet) { $box++ }
        if ($box -ge 8) { $p.Kill(); $p.WaitForExit(); "start ${i}: closed the runner's message box about the full stack"; break }
        if ((Get-Date) -gt $end) { $p.Kill(); $p.WaitForExit(); "start ${i}: TIMEOUT"; break }
    }
    "start ${i}: exit code $($p.ExitCode)"
    if (Select-String -Path "$out\run_$i.log" -Pattern 'RESULT=|CLICKS=DONE|SHOTS=DONE' -Quiet) { break }
}
if ($Mode -eq 'autotest') { Get-Content "$save\gmsentry_autotest_log.txt" } else { Get-Content "$out\run_*.log" | Select-String 'CLICKS|SHOTS|demo\]' | ForEach-Object { $_.Line } }
Get-ChildItem $save -Filter 'gmsentry_*' -File -ErrorAction SilentlyContinue | Copy-Item -Destination $out -Force
Select-String -Path "$out\run_*.log" -Pattern 'Win32 function failed|ERROR in|could not save' | Select-Object -First 5 | ForEach-Object { $_.Line }
