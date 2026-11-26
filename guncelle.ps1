# KalipPro deposundaki goruntuleyiciyi uygulamaya kopyalar ve APK derler.
Copy-Item "..\kalıpPro2\araclar\mobil3d\index.html" "assets\index.html" -Force
flutter build apk --release
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" "KalipPro3D.apk" -Force
