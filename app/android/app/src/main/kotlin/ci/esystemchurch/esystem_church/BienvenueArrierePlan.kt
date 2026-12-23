package ci.esystemchurch.esystem_church

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

data class ZoneBienvenueNative(
    val egliseId: String,
    val nom: String,
    val latitude: Double,
    val longitude: Double,
    val rayonMetres: Float,
)

object BienvenueArrierePlanStore {
    private const val PREFS = "bienvenue_arriere_plan"
    private const val ZONES = "zones"
    private const val ACTIF = "actif"
    private const val EN_ATTENTE = "eglise_notification"

    fun sauver(context: Context, zones: List<ZoneBienvenueNative>) {
        val tableau = JSONArray()
        zones.forEach { zone ->
            tableau.put(JSONObject().apply {
                put("eglise_id", zone.egliseId)
                put("nom", zone.nom)
                put("latitude", zone.latitude)
                put("longitude", zone.longitude)
                put("rayon_metres", zone.rayonMetres.toDouble())
            })
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(ZONES, tableau.toString())
            .putBoolean(ACTIF, zones.isNotEmpty())
            .apply()
    }

    fun zones(context: Context): List<ZoneBienvenueNative> {
        val brut = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(ZONES, "[]") ?: "[]"
        return try {
            val tableau = JSONArray(brut)
            List(tableau.length()) { index ->
                val item = tableau.getJSONObject(index)
                ZoneBienvenueNative(
                    item.getString("eglise_id"),
                    item.optString("nom"),
                    item.getDouble("latitude"),
                    item.getDouble("longitude"),
                    item.optDouble("rayon_metres", 150.0).toFloat(),
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun actif(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(ACTIF, false)

    fun effacer(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .remove(ZONES).putBoolean(ACTIF, false).apply()
    }

    fun sauverEnAttente(context: Context, egliseId: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(EN_ATTENTE, egliseId).apply()
    }

    fun consommerEnAttente(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val valeur = prefs.getString(EN_ATTENTE, null)
        prefs.edit().remove(EN_ATTENTE).apply()
        return valeur
    }
}

object BienvenueGeofence {
    private const val ACTION = "ci.esystemchurch.BIENVENUE_GEOFENCE"

    private fun pendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, BienvenueGeofenceReceiver::class.java)
            .setAction(ACTION)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        return PendingIntent.getBroadcast(context, 74101, intent, flags)
    }

    fun enregistrer(
        context: Context,
        zones: List<ZoneBienvenueNative>,
        succes: () -> Unit,
        echec: (String) -> Unit,
    ) {
        if (zones.isEmpty()) {
            echec("Aucune zone Bienvenue confirmée.")
            return
        }
        val geofences = zones.take(100).map { zone ->
            Geofence.Builder()
                .setRequestId(zone.egliseId)
                .setCircularRegion(
                    zone.latitude,
                    zone.longitude,
                    zone.rayonMetres.coerceIn(100f, 500f),
                )
                .setExpirationDuration(Geofence.NEVER_EXPIRE)
                .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_ENTER)
                .build()
        }
        val demande = GeofencingRequest.Builder()
            .setInitialTrigger(GeofencingRequest.INITIAL_TRIGGER_ENTER)
            .addGeofences(geofences)
            .build()
        try {
            LocationServices.getGeofencingClient(context)
                .addGeofences(demande, pendingIntent(context))
                .addOnSuccessListener {
                    BienvenueArrierePlanStore.sauver(context, zones.take(100))
                    succes()
                }
                .addOnFailureListener {
                    echec("Géofence refusée par Android. Vérifiez localisation toujours.")
                }
        } catch (_: SecurityException) {
            echec("Autorisation localisation toujours requise.")
        }
    }

    fun retirer(context: Context, termine: () -> Unit) {
        LocationServices.getGeofencingClient(context)
            .removeGeofences(pendingIntent(context))
            .addOnCompleteListener {
                BienvenueArrierePlanStore.effacer(context)
                termine()
            }
    }

    fun restaurer(context: Context) {
        if (!BienvenueArrierePlanStore.actif(context)) return
        if (ContextCompat.checkSelfPermission(
                context, Manifest.permission.ACCESS_FINE_LOCATION,
            ) != PackageManager.PERMISSION_GRANTED) return
        if (Build.VERSION.SDK_INT >= 29 &&
            ContextCompat.checkSelfPermission(
                context, Manifest.permission.ACCESS_BACKGROUND_LOCATION,
            ) != PackageManager.PERMISSION_GRANTED) return
        enregistrer(
            context,
            BienvenueArrierePlanStore.zones(context),
            {},
            {},
        )
    }
}

class BienvenueGeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val evenement = GeofencingEvent.fromIntent(intent) ?: return
        if (evenement.hasError()) return
        if (evenement.geofenceTransition != Geofence.GEOFENCE_TRANSITION_ENTER) return
        val zones = BienvenueArrierePlanStore.zones(context)
            .associateBy { it.egliseId }
        evenement.triggeringGeofences.orEmpty().forEach { geofence ->
            val zone = zones[geofence.requestId] ?: return@forEach
            notifier(context, zone)
        }
    }

    private fun notifier(context: Context, zone: ZoneBienvenueNative) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    "bienvenue",
                    "Bienvenue église",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Carte QR à l’arrivée à l’église"
                },
            )
        }
        val ouvrir = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("bienvenue_eglise_id", zone.egliseId)
        }
        val pending = PendingIntent.getActivity(
            context,
            zone.egliseId.hashCode(),
            ouvrir,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, "bienvenue")
            .setSmallIcon(android.R.drawable.ic_dialog_map)
            .setContentTitle("Bienvenue dans la maison du Seigneur.")
            .setContentText(zone.nom)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        try {
            manager.notify(zone.egliseId.hashCode(), notification)
        } catch (_: SecurityException) {
            // Notification refusée, détection gardée, aucun écran forcé.
        }
    }
}

class BienvenueBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            BienvenueGeofence.restaurer(context)
        }
    }
}

class BienvenueArrierePlanPlugin(private val activity: Activity) {
    private var resultatPermission: MethodChannel.Result? = null
    private var zonesEnAttente: List<ZoneBienvenueNative> = emptyList()
    private var etapePermission = 0

    fun enregistrer(engine: FlutterEngine) {
        MethodChannel(
            engine.dartExecutor.binaryMessenger,
            "ci.esystemchurch.esystem_church/bienvenue_arriere_plan",
        ).setMethodCallHandler { appel, resultat ->
            when (appel.method) {
                "statut" -> resultat.success(statut())
                "activer" -> activer(appel.argument<List<*>>("zones"), resultat)
                "desactiver" -> BienvenueGeofence.retirer(activity) {
                    resultat.success(statut())
                }
                "egliseNotificationEnAttente" -> {
                    val intentId = activity.intent
                        ?.getStringExtra("bienvenue_eglise_id")
                    activity.intent?.removeExtra("bienvenue_eglise_id")
                    resultat.success(
                        intentId ?: BienvenueArrierePlanStore
                            .consommerEnAttente(activity),
                    )
                }
                else -> resultat.notImplemented()
            }
        }
        BienvenueGeofence.restaurer(activity)
    }

    private fun permission(nom: String): Boolean =
        ContextCompat.checkSelfPermission(activity, nom) ==
            PackageManager.PERMISSION_GRANTED

    private fun statut(): Map<String, Any> {
        val zones = BienvenueArrierePlanStore.zones(activity)
        return mapOf(
            "supporte" to true,
            "actif" to (BienvenueArrierePlanStore.actif(activity) && zones.isNotEmpty()),
            "permission_arriere_plan" to
                (Build.VERSION.SDK_INT < 29 ||
                    permission(Manifest.permission.ACCESS_BACKGROUND_LOCATION)),
            "permission_notifications" to
                (Build.VERSION.SDK_INT < 33 ||
                    permission(Manifest.permission.POST_NOTIFICATIONS)),
            "zones" to zones.size,
            "message" to "",
        )
    }

    private fun activer(brut: List<*>?, resultat: MethodChannel.Result) {
        zonesEnAttente = brut.orEmpty().mapNotNull { item ->
            val map = item as? Map<*, *> ?: return@mapNotNull null
            val id = map["eglise_id"] as? String ?: return@mapNotNull null
            val lat = (map["latitude"] as? Number)?.toDouble()
                ?: return@mapNotNull null
            val lon = (map["longitude"] as? Number)?.toDouble()
                ?: return@mapNotNull null
            ZoneBienvenueNative(
                id,
                map["nom"] as? String ?: "",
                lat,
                lon,
                ((map["rayon_metres"] as? Number)?.toFloat() ?: 150f)
                    .coerceIn(100f, 500f),
            )
        }.take(100)
        if (zonesEnAttente.isEmpty()) {
            resultat.success(statut() + ("message" to "Aucune zone confirmée."))
            return
        }
        resultatPermission = resultat
        etapePermission = 0
        demanderPermissions()
    }

    private fun demanderPermissions() {
        when {
            !permission(Manifest.permission.ACCESS_FINE_LOCATION) -> {
                etapePermission = 1
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(
                        Manifest.permission.ACCESS_FINE_LOCATION,
                        Manifest.permission.ACCESS_COARSE_LOCATION,
                    ),
                    74102,
                )
            }
            Build.VERSION.SDK_INT >= 29 &&
                !permission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) -> {
                etapePermission = 2
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION),
                    74103,
                )
            }
            Build.VERSION.SDK_INT >= 33 &&
                !permission(Manifest.permission.POST_NOTIFICATIONS) -> {
                etapePermission = 3
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    74104,
                )
            }
            else -> enregistrerZones()
        }
    }

    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode !in 74102..74104) return false
        val resultat = resultatPermission ?: return true
        if (etapePermission == 1 &&
            !permission(Manifest.permission.ACCESS_FINE_LOCATION)) {
            resultatPermission = null
            resultat.success(
                statut() + ("message" to "Localisation précise refusée."),
            )
            return true
        }
        if (etapePermission == 2 && Build.VERSION.SDK_INT >= 29 &&
            !permission(Manifest.permission.ACCESS_BACKGROUND_LOCATION)) {
            resultatPermission = null
            resultat.success(
                statut() + ("message" to
                    "Choisissez Autoriser tout le temps dans les réglages."),
            )
            return true
        }
        demanderPermissions()
        return true
    }

    private fun enregistrerZones() {
        val resultat = resultatPermission ?: return
        resultatPermission = null
        BienvenueGeofence.enregistrer(
            activity,
            zonesEnAttente,
            { resultat.success(statut()) },
            { message -> resultat.success(statut() + ("message" to message)) },
        )
    }
}
