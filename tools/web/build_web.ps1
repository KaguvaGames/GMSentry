# Builds the demo for HTML5 with Igor, from a copy of the project:  build_web.ps1 -Work <folder>     Result: <Work>\site
param([string]$Work = "$env:TEMP\gmsentry_web")
$ErrorActionPreference = 'Continue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$rtRoot = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
$rt = (Get-ChildItem $rtRoot -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
$uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
$copy = "$Work\project"; $zip = "$Work\build\web.zip"; $log = "$Work\igor_web.log"
Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", "$Work\build", "$Work\site", $copy -ErrorAction SilentlyContinue
# Igor zips the whole folder the zip goes to: keep it apart from the cache
New-Item -ItemType Directory -Force "$Work\build" | Out-Null
robocopy "$repo\source\GMSentry_gml" $copy /MIR /XD "$repo\source\GMSentry_gml\extensions\GMSentry\source" /NFL /NDL /NJH /NJS /NP | Out-Null
Push-Location $Work
& "$rt\bin\igor\windows\x64\Igor.exe" -j=4 "--project=$copy\GMSentry.yyp" "--rp=$rt" "--uf=$($uf.FullName)" "--cache=$Work\cache" "--temp=$Work\temp" "--of=$zip" "--tf=$zip" -r=VM -- HTML5 zip *> $log
Pop-Location
if (-not (Test-Path $zip)) { 'HTML5 COMPILE FAILED'; Select-String -Path $log -Pattern 'error' | Select-Object -First 30 | ForEach-Object { $_.Line }; Get-Content $log -Tail 25; exit 1 }
Expand-Archive $zip -DestinationPath "$Work\site" -Force
"html5 build ok ($(Split-Path $rt -Leaf))"
