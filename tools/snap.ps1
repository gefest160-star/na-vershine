# Серия скриншотов игры: snap.ps1 -Out <папка> -Specs "имя shot=apartment ch=1 ...", ...
# Пишет <папка>\<имя>.png и <имя>.log, печатает ошибки скриптов; в конце — общий лист sheet.jpg.
param([string]$Out, [string[]]$Specs, [int]$Cols = 2)
$G = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$proj = Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Force $Out | Out-Null
$names = @()
foreach ($spec in $Specs) {
    $parts = $spec -split "\s+"
    $name = $parts[0]
    $ga = ($parts[1..($parts.Count-1)] | ForEach-Object { "--" + $_ }) -join " "
    cmd /c "`"$G`" --path `"$proj`" -- $ga --out=$Out\$name.png > $Out\$name.log 2>&1"
    $err = Select-String "$Out\$name.log" -Pattern "SCRIPT ERROR|ERROR:" | Select-Object -First 3 | ForEach-Object { $_.Line }
    "$name : $($err -join ' | ')"
    $names += $name
}
$py = Join-Path $proj "tools\.venv\Scripts\python.exe"
$list = $names -join ","
& $py -I -c @"
from PIL import Image
import os
names='$list'.split(','); cols=$Cols; W=800 if cols==2 else 1600
ims=[Image.open(os.path.join(r'$Out',n+'.png')).convert('RGB') for n in names if os.path.exists(os.path.join(r'$Out',n+'.png'))]
if ims:
    h=int(W*ims[0].height/ims[0].width)
    s=Image.new('RGB',(W*cols,h*((len(ims)+cols-1)//cols)))
    for i,im in enumerate(ims): s.paste(im.resize((W,h)),((i%cols)*W,(i//cols)*h))
    s.save(os.path.join(r'$Out','sheet.jpg'),quality=85)
"@
