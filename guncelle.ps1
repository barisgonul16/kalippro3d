# KalipPro deposundaki goruntuleyiciyi uygulamaya cevirir ve APK derler.
# (Klasor adindaki Turkce harf icin joker: PowerShell 5.1 BOM'suz dosyada bozar.)
Set-Location $PSScriptRoot
$kaynak = (Get-ChildItem .. -Directory -Filter "kal*pPro2" | Select-Object -First 1).FullName
python "$kaynak\araclar\mobil3d\uygulama_html.py" "assets\index.html"
if ($LASTEXITCODE -ne 0) { throw "sayfa cevrilemedi" }
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "APK derlenemedi" }
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" "KalipPro3D.apk" -Force
