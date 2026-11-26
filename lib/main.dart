// KalipPro 3D: masaustu KalipPro'nun "Telefon icin 3D Aktar" ile yazdigi
// .kalip3d dosyasini acar. Gorunum, KalipPro deposundaki
// araclar/mobil3d/index.html (assets/index.html'e kopyalanir) - tarayicidaki
// sayfanin aynisi; dosya baytlari Android'den (MainActivity) gelir.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KalipApp());
}

class KalipApp extends StatelessWidget {
  const KalipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'KalipPro 3D',
      debugShowCheckedModeBanner: false,
      home: Goruntuleyici(),
    );
  }
}

class Goruntuleyici extends StatefulWidget {
  const Goruntuleyici({super.key});

  @override
  State<Goruntuleyici> createState() => _GoruntuleyiciState();
}

class _GoruntuleyiciState extends State<Goruntuleyici> {
  static const _kanal = MethodChannel('kalippro3d/dosya');
  static const _parcaBoyu = 512 * 1024; // base64 karakteri
  late final WebViewController _web;
  bool _sayfaHazir = false;
  Map? _bekleyen;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF1B2026))
      ..addJavaScriptChannel('KalipApp', onMessageReceived: _mesaj)
      ..loadFlutterAsset('assets/index.html');
    _kanal.setMethodCallHandler((call) async {
      if (call.method == 'yeni' && call.arguments is Map) {
        await _gonder(call.arguments as Map);
      }
      return null;
    });
  }

  Future<void> _mesaj(JavaScriptMessage m) async {
    if (m.message == 'hazir') {
      _sayfaHazir = true;
      final b = _bekleyen ?? await _kanal.invokeMethod<Map>('bekleyen');
      _bekleyen = null;
      if (b != null) await _gonder(b);
    } else if (m.message == 'ac') {
      final b = await _kanal.invokeMethod<Map>('sec');
      if (b != null) await _gonder(b);
    }
  }

  Future<void> _gonder(Map d) async {
    if (!_sayfaHazir) {
      _bekleyen = d;
      return;
    }
    final hata = d['hata'];
    if (hata != null) {
      await _web.runJavaScript(
          'kpDosya.hata(${jsonEncode('Dosya açılamadı: $hata')})');
      return;
    }
    final veri = d['veri'] as Uint8List;
    final ad = (d['ad'] as String?) ?? 'model.kalip3d';
    final b64 = base64Encode(veri);
    await _web.runJavaScript('kpDosya.bas(${jsonEncode(ad)})');
    for (var i = 0; i < b64.length; i += _parcaBoyu) {
      final son = i + _parcaBoyu < b64.length ? i + _parcaBoyu : b64.length;
      await _web.runJavaScript("kpDosya.parca('${b64.substring(i, son)}')");
    }
    await _web.runJavaScript('kpDosya.bitti()');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1B2026),
      body: SafeArea(child: WebViewWidget(controller: _web)),
    );
  }
}
