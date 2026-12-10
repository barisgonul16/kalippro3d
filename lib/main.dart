// KalipPro 3D: masaustu KalipPro'nun "Telefon icin 3D Aktar" ile yazdigi
// .kalip3d dosyasini acar. Gorunum, KalipPro deposundaki
// araclar/mobil3d/index.html (assets/index.html'e kopyalanir) - tarayicidaki
// sayfanin aynisi; dosya baytlari Android'den (MainActivity) gelir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

// Guncelleme (SantiyePro ile ayni yol): GitHub'daki version.json, APK
// "releases/latest" icinde KalipPro3D.apk.
const _depo = 'https://github.com/barisgonul16/kalippro3d';
const _surumJson =
    'https://raw.githubusercontent.com/barisgonul16/kalippro3d/main/version.json';
const _apkAdresi = '$_depo/releases/latest/download/KalipPro3D.apk';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Color(0xFFFFFFFF),
      statusBarIconBrightness: Brightness.dark));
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
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..addJavaScriptChannel('KalipApp', onMessageReceived: _mesaj)
      ..loadFlutterAsset('assets/index.html');
    // telefonun buyuk yazi ayari dugmeleri tasirip kesmesin
    final p = _web.platform;
    if (p is AndroidWebViewController) p.setTextZoom(100);
    _kanal.setMethodCallHandler((call) async {
      if (call.method == 'yeni' && call.arguments is Map) {
        await _gonder(call.arguments as Map);
      }
      return null;
    });
  }

  Future<void> _mesaj(JavaScriptMessage m) async {
    if (m.message.startsWith('kayit:')) {
      debugPrint('KalipPro3D ${m.message}');
    } else if (m.message.startsWith('tema:')) {
      // yalniz durum cubugu: setState WebView'i yeniden kurunca 3D (WebGL)
      // cizimi kayboluyordu (2026-12-02)
      final gece = m.message == 'tema:gece';
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Color(gece ? 0xFF1B2026 : 0xFFFFFFFF),
          statusBarIconBrightness: gece ? Brightness.light : Brightness.dark));
    } else if (m.message == 'hazir') {
      _sayfaHazir = true;
      final b = _bekleyen ?? await _kanal.invokeMethod<Map>('bekleyen');
      _bekleyen = null;
      if (b != null) await _gonder(b);
      await _sonlariYolla();
      _guncellemeBak();
    } else if (m.message.startsWith('pdf-bas:')) {
      // dokumlerin PDF'i sayfadan parca parca (base64) gelir
      _pdfAd = m.message.substring(8);
      _pdf = StringBuffer();
    } else if (m.message.startsWith('pdf-parca:')) {
      _pdf?.write(m.message.substring(10));
    } else if (m.message == 'pdf-bitti') {
      final b = _pdf;
      _pdf = null;
      if (b != null) await _pdfPaylas(_pdfAd, b.toString());
    } else if (m.message.startsWith('metin:')) {
      // malzeme listesi, dokum raporu, saha notlari: yazi olarak (WhatsApp)
      await SharePlus.instance.share(ShareParams(text: m.message.substring(6)));
    } else if (m.message.startsWith('ekran:')) {
      // sahada modele bakarken ekran kararmasin (menuden kapatilabilir)
      await _kanal.invokeMethod('ekranAcik', m.message == 'ekran:1');
    } else if (m.message.startsWith('paylas:')) {
      await _paylas(m.message.substring(7));
    } else if (m.message == 'guncelle') {
      await launchUrl(Uri.parse(_apkAdresi), mode: LaunchMode.externalApplication);
    } else if (m.message.startsWith('son:')) {
      final k = await _sonKlasor();
      final f = File('${k.path}/${_temiz(m.message.substring(4))}');
      if (await f.exists()) {
        final l = await _sonListe();
        final o = l.firstWhere((e) => e['dosya'] == m.message.substring(4),
            orElse: () => {'ad': m.message.substring(4)});
        await _gonder({'veri': await f.readAsBytes(), 'ad': o['ad']});
      } else {
        await _web.runJavaScript(
            'kpDosya.hata(${jsonEncode('Dosya artık yok; listeden çıkarıldı.')})');
        await _sonSil(m.message.substring(4));
      }
    } else if (m.message.startsWith('son-sil:')) {
      await _sonSil(m.message.substring(8));
    } else if (m.message == 'ac') {
      final b = await _kanal.invokeMethod<Map>('sec');
      if (b != null) await _gonder(b);
    }
  }

  StringBuffer? _pdf;
  String _pdfAd = 'KalipPro.pdf';

  Future<void> _pdfPaylas(String ad, String b64) async {
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/${ad.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}');
      await f.writeAsBytes(base64Decode(b64));
      await SharePlus.instance.share(ShareParams(
          files: [XFile(f.path, mimeType: 'application/pdf')], text: ad));
    } catch (e) {
      await _web.runJavaScript('kpDosya.hata(${jsonEncode('PDF paylaşılamadı: $e')})');
    }
  }

  /// Ekran goruntusu (sayfa JPEG'i base64 verir) WhatsApp vb. ile paylasilir.
  Future<void> _paylas(String b64) async {
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/kalippro_ekran.jpg');
      await f.writeAsBytes(base64Decode(b64));
      await SharePlus.instance.share(ShareParams(
          files: [XFile(f.path, mimeType: 'image/jpeg')], text: 'KalipPro 3D'));
    } catch (e) {
      await _web.runJavaScript('kpDosya.hata(${jsonEncode('Paylaşılamadı: $e')})');
    }
  }

  /// Yeni surum varsa sayfanin ustunde bildirim (Flutter penceresi degil:
  /// WebView'in ustundeki Flutter katmani 3D cizimi bozabiliyordu).
  Future<void> _guncellemeBak() async {
    try {
      final bilgi = await PackageInfo.fromPlatform();
      final yanit = await http
          .get(Uri.parse('$_surumJson?t=${DateTime.now().millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 8));
      if (yanit.statusCode != 200) return;
      final j = jsonDecode(yanit.body) as Map<String, dynamic>;
      final yeni = (j['version'] as String? ?? '').split('+');
      final yeniNo = int.tryParse(yeni.length > 1 ? yeni[1] : '') ?? 0;
      // islemciye gore bolunmus APK'da Android numaranin basina 1000 x ABI
      // ekler (arm64: 2006); karsilastirma son uc hanede
      final buNo = (int.tryParse(bilgi.buildNumber) ?? 0) % 1000;
      if (yeniNo > buNo) {
        await _web.runJavaScript('kpGuncelleme(${jsonEncode({
          'surum': yeni[0],
          'notlar': j['notes'] ?? ''
        })})');
      }
    } catch (_) {
      // internet yok / depo yok: sessiz
    }
  }

  // ---- Son acilanlar: acilan dosyanin kopyasi uygulama klasorunde saklanir
  // (WhatsApp/indirilenler adresinin izni sonra dusebiliyor); en cok 10 dosya
  static const _sonSiniri = 10;

  Future<Directory> _sonKlasor() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/son');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  String _temiz(String ad) => ad.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  Future<List<Map<String, dynamic>>> _sonListe() async {
    try {
      final f = File('${(await _sonKlasor()).path}/liste.json');
      if (!await f.exists()) return [];
      return (jsonDecode(await f.readAsString()) as List)
          .cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<void> _sonYaz(List<Map<String, dynamic>> l) async {
    final k = await _sonKlasor();
    await File('${k.path}/liste.json').writeAsString(jsonEncode(l));
  }

  Future<void> _sonlariYolla() async {
    if (!_sayfaHazir) return;
    await _web.runJavaScript('kpSonlar(${jsonEncode(await _sonListe())})');
  }

  Future<void> _sonEkle(String ad, Uint8List veri) async {
    try {
      final k = await _sonKlasor();
      final dosya = _temiz(ad);
      final f = File('${k.path}/$dosya');
      if (!await f.exists() || await f.length() != veri.length) {
        await f.writeAsBytes(veri);
      }
      final l = await _sonListe()..removeWhere((e) => e['dosya'] == dosya);
      l.insert(0, {
        'ad': ad,
        'dosya': dosya,
        'tarih': DateTime.now().millisecondsSinceEpoch,
        'boy': veri.length
      });
      while (l.length > _sonSiniri) {
        final at = l.removeLast();
        final af = File('${k.path}/${at['dosya']}');
        if (await af.exists()) await af.delete();
      }
      await _sonYaz(l);
      await _sonlariYolla();
    } catch (e) {
      debugPrint('KalipPro3D son: $e');
    }
  }

  Future<void> _sonSil(String dosya) async {
    final k = await _sonKlasor();
    final l = await _sonListe()..removeWhere((e) => e['dosya'] == dosya);
    final f = File('${k.path}/${_temiz(dosya)}');
    if (await f.exists()) await f.delete();
    await _sonYaz(l);
    await _sonlariYolla();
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
    await _sonEkle(ad, veri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      body: SafeArea(child: WebViewWidget(controller: _web)),
    );
  }
}
