package PACKAGE_NAME

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

// Houmti : canal de notifications « important » → son + bandeau qui s'affiche en haut de l'écran (comme Messenger)
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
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
