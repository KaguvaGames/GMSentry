param([string]$Mode = '', [Parameter(Mandatory)][string]$Out, [string]$Android = "D:\Android")
# Builds the demo APK from a COPY of the project (never the repo folder).
#   powershell -ExecutionPolicy Bypass -File tools\windows\apk.ps1 -Out <folder> [-Mode autotest|clicks] [-Android <folder>]
# Output: <Out>\gmsentry-<demo or autotest>-debugkey-<yyyyMMdd-HHmm>-<commit>.apk, a release build signed with Android's
# debug key (install it with: adb install -r <apk>). -Mode autotest: it runs its self-test by itself.
# The -Android folder holds jdk17, sdk and gm_user, a copy of GameMaker's user folder (licence + local_settings.json
# with the jdk / sdk / ndk paths), so the IDE's own settings stay untouched. Runtime 2024.14.4.268.
# Igor's release build stops at Gradle without a keystore: the script then removes the empty release signing from the
# generated Gradle project, signs with the debug key and runs assembleRelease itself.
$ErrorActionPreference = "Continue"  # PowerShell 5 turns a native tool's stderr into errors: failures are checked below
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$project = "$repo\source\GMSentry_gml"
$rt = "C:\ProgramData\GameMakerStudio2\Cache\runtimes\runtime-2024.14.4.268"
$igor = "$rt\bin\igor\windows\x64\Igor.exe"
$env:JAVA_HOME = "$Android\jdk17"; $env:ANDROID_HOME = "$Android\sdk"; $env:ANDROID_SDK_ROOT = "$Android\sdk"
$env:GRADLE_OPTS = "-Dorg.gradle.daemon=false"

$stamp = Get-Date -Format "yyyyMMdd-HHmm"
$commit = (git -C $repo rev-parse --short HEAD 2>$null)
if (-not $commit) { $commit = "nocommit" } else { $commit = $commit.Trim() }
if (git -C $repo status --porcelain 2>$null) { $commit += "-dirty" }
$src = "$Out\src_$stamp"
New-Item -ItemType Directory -Force $src | Out-Null
robocopy $project $src /E /XD "$project\extensions\GMSentry\source" /NFL /NDL /NJH /NJS /NP | Out-Null

# phones (arm64) and emulators (x86_64)
$opt = "$src\options\android\options_android.yy"
[IO.File]::WriteAllText($opt, [IO.File]::ReadAllText($opt).Replace('"option_android_arch_x86_64":false', '"option_android_arch_x86_64":true'))
$kind = 'demo'
if ($Mode) {
    # the demo starts its test by itself when this file is inside (see demo_switch)
    $kind = $Mode
    New-Item -ItemType Directory -Force "$src\datafiles" | Out-Null
    [IO.File]::WriteAllText("$src\datafiles\demo_switches.txt", "$Mode=1")
    $yyp = "$src\GMSentry.yyp"
    $inc = '{"$GMIncludedFile":"","%Name":"demo_switches.txt","CopyToMask":-1,"filePath":"datafiles","name":"demo_switches.txt","resourceType":"GMIncludedFile","resourceVersion":"2.0",},'
    [IO.File]::WriteAllText($yyp, [IO.File]::ReadAllText($yyp).Replace('"IncludedFiles":[', '"IncludedFiles":[' + "`n    " + $inc))
}
$pkg = "com.kaguva.gmsentry"

$log = "$Out\igor_$stamp.log"
Start-Process -WindowStyle Hidden "$env:ANDROID_HOME\platform-tools\adb.exe" "start-server"; Start-Sleep 3
Push-Location $src   # Igor writes output\<Project> under the folder it starts from: keep it in the copy
& $igor -j=2 "--project=$src\GMSentry.yyp" "--user=$Android\gm_user" "--runtimePath=$rt" "--cache=$src\_cache" "--temp=$src\_temp" "--config=Default" "--tf=$src\GMSentry.apk" -- Android Package *> $log
Pop-Location
$proj = "$src\_cache\android\Default"
$gradle = "$proj\$pkg\build.gradle"
if (-not (Test-Path $gradle)) { throw "Igor made no Gradle project: see $log" }
$g = [IO.File]::ReadAllText($gradle)
$g = [regex]::Replace($g, "(?s)\tsigningConfigs \{.*?\n    \}\r?\n", "", 1)
$g = $g.Replace("signingConfig signingConfigs.release", "")
$g = $g.Replace("getIsDefault().set(true)", "getIsDefault().set(true)`n`t`t`tsigningConfig signingConfigs.debug$(if ($Mode) { "`n`t`t`tdebuggable true" })")
[IO.File]::WriteAllText($gradle, $g)
# Android blocks http, also to this computer. The demo needs it for the pretend server (adb reverse tcp:18990 tcp:18990); a real game uses https
$mf = "$proj\$pkg\src\main\AndroidManifest.xml"
[IO.File]::WriteAllText($mf, ([regex]'<application ').Replace([IO.File]::ReadAllText($mf), '<application android:usesCleartextTraffic="true" ', 1))
Remove-Item "$proj\$pkg\build\outputs\apk\release\*.apk" -ErrorAction SilentlyContinue
& cmd /c "`"$proj\gradle\gradlew.bat`" --no-daemon -p `"$proj`" assembleRelease" *>> $log
$apk = Get-ChildItem "$proj\$pkg\build\outputs\apk\release\*.apk" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $apk) { throw "No APK: see $log" }
$final = "$Out\gmsentry-$kind-debugkey-$stamp-$commit.apk"
Copy-Item $apk $final
"APK: $final ($([math]::Round((Get-Item $final).Length/1MB, 1)) MB)"
"Log: $log"
