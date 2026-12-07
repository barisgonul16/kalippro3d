package com.barisgonul.kalippro3d

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * .kalip3d dosyasina dokununca (WhatsApp, Drive, Dosyalar: "Birlikte ac") ya da
 * paylasinca uygulama acilir; dosyanin baytlari Flutter'a verilir.
 * Kanal "kalippro3d/dosya":
 *   bekleyen -> {ad, veri} ya da null (uygulamayi acan dosya)
 *   sec      -> dosya secici; {ad, veri} ya da null
 *   yeni     <- uygulama acikken gelen dosya (Flutter'a bildirilir)
 *   ekranAcik(bool) -> ekran kararmasin / kararabilir
 */
class MainActivity : FlutterActivity() {
    private val kanalAdi = "kalippro3d/dosya"
    private val secimKodu = 4242
    private var kanal: MethodChannel? = null
    private var bekleyen: Uri? = null
    private var secimSonucu: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        bekleyen = dosyaUri(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val k = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, kanalAdi)
        kanal = k
        k.setMethodCallHandler { call, result ->
            when (call.method) {
                "bekleyen" -> {
                    val u = bekleyen
                    bekleyen = null
                    result.success(if (u == null) null else oku(u))
                }
                "sec" -> {
                    secimSonucu?.success(null)
                    secimSonucu = result
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(i, secimKodu)
                }
                "ekranAcik" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val u = dosyaUri(intent) ?: return
        val k = kanal
        if (k == null) {
            bekleyen = u
        } else {
            k.invokeMethod("yeni", oku(u))
        }
    }

    @Deprecated("startActivityForResult")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != secimKodu) return
        val r = secimSonucu ?: return
        secimSonucu = null
        val u = data?.data
        r.success(if (resultCode == Activity.RESULT_OK && u != null) oku(u) else null)
    }

    private fun dosyaUri(i: Intent?): Uri? {
        if (i == null) return null
        return when (i.action) {
            Intent.ACTION_VIEW -> i.data
            Intent.ACTION_SEND -> {
                @Suppress("DEPRECATION")
                i.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
            }
            else -> null
        }
    }

    private fun oku(u: Uri): Map<String, Any?> {
        return try {
            var ad: String? = null
            contentResolver.query(u, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) ad = c.getString(0) }
            if (ad == null) ad = u.lastPathSegment
            val veri = contentResolver.openInputStream(u)?.use { it.readBytes() }
            if (veri == null) mapOf("hata" to "Dosya okunamadi") else mapOf("ad" to ad, "veri" to veri)
        } catch (e: Exception) {
            mapOf("hata" to (e.message ?: "Dosya okunamadi"))
        }
    }
}
