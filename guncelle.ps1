# KalipPro deposundaki goruntuleyiciyi uygulamaya cevirir ve APK derler.
# (Klasor adindaki Turkce harf icin joker: PowerShell 5.1 BOM'suz dosyada bozar.)
# Cikti: KalipPro3D.apk (arm64, bugunku telefonlar, ~16 MB) ve
#        KalipPro3D-eski-telefon.apk (32 bit, eski telefonlar)
Set-Location $PSScriptRoot
$kaynak = (Get-ChildItem .. -Directory -Filter "kal*pPro2" | Select-Object -First 1).FullName
python "$kaynak\araclar\mobil3d\uygulama_html.py" "assets\index.html"
if ($LASTEXITCODE -ne 0) { throw "sayfa cevrilemedi" }
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
if ($LASTEXITCODE -ne 0) { throw "APK derlenemedi" }
Copy-Item "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk" "KalipPro3D.apk" -Force
Copy-Item "build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk" "KalipPro3D-eski-telefon.apk" -Force
