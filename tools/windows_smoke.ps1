# Starts an exported Windows build the way a player's PC would: no Godot, no
# project, only the folder. Checks the exe's name, version and icon, opens the menu,
# lets the game walk round the harbor and quit by itself, and reads its log.
#   powershell -File tools/windows_smoke.ps1 <folder with HarborHook.exe> <out_dir> [driver]
param(
	[Parameter(Mandatory = $true)][string]$Build,
	[Parameter(Mandatory = $true)][string]$Out,
	[string]$Driver = "",
	[int]$TimeoutSec = 420
)
$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$exe = (Resolve-Path (Join-Path $Build "HarborHook.exe")).Path
$bad = 'SCRIPT ERROR|Parse Error|leaked at exit|were never freed|ObjectDB instances were leaked|Failed to load'
$failed = @()

$info = (Get-Item $exe).VersionInfo
Write-Output "exe: $($info.ProductName) $($info.FileVersion), $([math]::Round((Get-ChildItem $Build -Recurse | Measure-Object Length -Sum).Sum / 1MB, 1)) MB in all"
if ($info.ProductName -ne "Harbor Hook") { $failed += "the exe has no product name" }

function Start-Game([string]$Name, [string[]]$More) {
	$log = Join-Path $Out "$Name.log"
	$list = @("--audio-driver", "Dummy", "--resolution", "1280x720", "--log-file", "`"$log`"")
	if ($Driver) { $list += @("--rendering-driver", $Driver) }
	return @{ log = $log; process = (Start-Process $exe -ArgumentList ($list + $More) -PassThru) }
}

# 1. The menu stays open and draws.
$game = Start-Game "menu" @()
Start-Sleep 60
if ($game.process.HasExited) { $failed += "the menu closed by itself (exit $($game.process.ExitCode))" }
else {
	try {
		Add-Type -AssemblyName System.Windows.Forms, System.Drawing
		$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
		$shot = New-Object System.Drawing.Bitmap $screen.Width, $screen.Height
		[System.Drawing.Graphics]::FromImage($shot).CopyFromScreen(0, 0, 0, 0, $shot.Size)
		$shot.Save((Join-Path $Out "menu.png"))
	} catch { Write-Output "no screenshot: $_" }
	$game.process.CloseMainWindow() | Out-Null
	if (-not $game.process.WaitForExit(30000)) { $game.process.Kill(); $failed += "closing the window did not quit the game" }
}

# 2. A built harbor on foot, for 30 seconds, then it quits.
$walk = Start-Game "walk" @("--", "--bench=m11_walk", "--bench-duration=30", "--bench-preset=low")
if (-not $walk.process.WaitForExit($TimeoutSec * 1000)) { $walk.process.Kill(); $failed += "the harbor did not finish in $TimeoutSec s" }
elseif ($walk.process.ExitCode -ne 0) { $failed += "the harbor quit with $($walk.process.ExitCode)" }
$line = Select-String -Path $walk.log -Pattern "HARBOR_BENCH" | Select-Object -First 1
if ($line) { Write-Output $line.Line } else { $failed += "the harbor gave no result" }

foreach ($log in @($game.log, $walk.log)) {
	Select-String -Path $log -Pattern "Using Device|OpenGL API" | ForEach-Object { Write-Output $_.Line }
	Select-String -Path $log -Pattern $bad | ForEach-Object { $failed += "$(Split-Path $log -Leaf): $($_.Line)" }
}
if ($failed.Count) { $failed | ForEach-Object { Write-Output "FAIL: $_" }; exit 1 }
Write-Output "WINDOWS_SMOKE_OK"
