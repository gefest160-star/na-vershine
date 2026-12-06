# Полная проверка кита: (по желанию) пересобрать в Blender, импортировать в Godot, сверить с манифестом.
#   powershell tools\check_kit.ps1            — только импорт и проверка
#   powershell tools\check_kit.ps1 -Rebuild   — сначала пересобрать модели в Blender (без рендеров)
param([switch]$Rebuild)
$proj = Split-Path -Parent $PSScriptRoot
if ($Rebuild) {
    $blender = "C:\Program Files (x86)\Steam\steamapps\common\Blender\blender.exe"
    $o = & $blender --background --python "$proj\blender\build_kit.py" -- --no-photo --no-render 2>&1 | Out-String
    $o -split "`n" | Where-Object { $_ -match "Error|Traceback|EXCEPTION|сохранено|  ! " }
}
$godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe" -Filter "*console.exe").FullName
& $godot --headless --path $proj --import 2>&1 | Out-Null
& $godot --headless --path $proj --script res://devtools/validate_kit.gd 2>&1 | Where-Object { $_ -notmatch "^Godot Engine" }
exit $LASTEXITCODE