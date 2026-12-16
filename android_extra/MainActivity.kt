package PACKAGE_NAME

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Houmti : canal de notifications « important » → son + bandeau qui s'affiche en haut de l'écran (comme Messenger)
class MainActivity : FlutterActivity() {
    // « Partager → Lena » depuis Instagram, Facebook, TikTok : le texte partagé (avec le lien du post)
    private var shareChannel: MethodChannel? = null
    private var pendingShare: String? = null

    private fun sharedText(i: Intent?): String? {
        if (i == null || i.action != Intent.ACTION_SEND) return null
        if (i.type?.startsWith("text/") != true) return null
        val parts = listOfNotNull(i.getStringExtra(Intent.EXTRA_TEXT), i.getStringExtra(Intent.EXTRA_SUBJECT))
        val t = parts.joinToString(" ").trim()
        return if (t.isEmpty()) null else t
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lena/share")
        ch.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                // L'app vient de démarrer par un partage (ou un partage attend) : on le donne une seule fois
                result.success(pendingShare)
                pendingShare = null
            } else {
                result.notImplemented()
            }
        }
        shareChannel = ch
    }

    // App déjà ouverte : un nouveau partage arrive ici (pas de deuxième copie de l'app)
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val t = sharedText(intent) ?: return
        pendingShare = t
        shareChannel?.invokeMethod("shared", null)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingShare = sharedText(intent)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "houmti_alerts",
                "Houmti",
                NotificationManager.IMPORTANCE_HIGH
            )
            channel.description = "Commandes, réservations, devis et messages"
            channel.enableVibration(true)
            channel.enableLights(true)
            channel.setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
