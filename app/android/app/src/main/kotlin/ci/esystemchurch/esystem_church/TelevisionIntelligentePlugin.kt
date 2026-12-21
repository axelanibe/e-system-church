package ci.esystemchurch.esystem_church

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import androidx.mediarouter.media.MediaRouteSelector
import androidx.mediarouter.media.MediaRouter
import com.google.android.gms.cast.CastDevice
import com.google.android.gms.cast.CastMediaControlIntent
import com.google.android.gms.cast.MediaInfo
import com.google.android.gms.cast.MediaLoadRequestData
import com.google.android.gms.cast.MediaMetadata
import com.google.android.gms.cast.framework.CastContext
import com.google.android.gms.cast.framework.CastSession
import com.google.android.gms.cast.framework.SessionManagerListener
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.Inet4Address
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import kotlin.concurrent.thread

/**
 * Pont Google Cast réel et verrou multicast Android.
 * Découverte MediaRouter, session Cast, envoi média local tokenisé.
 * DLNA et Roku passent par Dart, jamais simulés ici.
 */
class TelevisionIntelligentePlugin(private val context: Context) :
    MethodChannel.MethodCallHandler {
    private val principal = Handler(Looper.getMainLooper())
    private val serveur = ServeurContenuTelevision()
    private var resultatConnexion: MethodChannel.Result? = null
    private var televisionAttendue = ""
    private var delaiConnexion: Runnable? = null
    private var verrouMulticast: WifiManager.MulticastLock? = null

    private val selecteur: MediaRouteSelector
        get() = MediaRouteSelector.Builder()
            .addControlCategory(
                CastMediaControlIntent.categoryForCast(
                    CastMediaControlIntent.DEFAULT_MEDIA_RECEIVER_APPLICATION_ID
                )
            )
            .build()

    private val ecouteSession = object : SessionManagerListener<CastSession> {
        override fun onSessionStarting(session: CastSession) = Unit
        override fun onSessionStarted(session: CastSession, sessionId: String) {
            terminerConnexion(session, null)
        }

        override fun onSessionStartFailed(session: CastSession, error: Int) {
            terminerConnexion(null, "Connexion télévision refusée ou impossible.")
        }

        override fun onSessionEnding(session: CastSession) = Unit
        override fun onSessionEnded(session: CastSession, error: Int) = Unit
        override fun onSessionResuming(session: CastSession, sessionId: String) = Unit
        override fun onSessionResumed(session: CastSession, wasSuspended: Boolean) {
            terminerConnexion(session, null)
        }

        override fun onSessionResumeFailed(session: CastSession, error: Int) {
            terminerConnexion(null, "Reconnexion télévision impossible.")
        }

        override fun onSessionSuspended(session: CastSession, reason: Int) = Unit
    }

    fun enregistrer(engine: FlutterEngine) {
        MethodChannel(
            engine.dartExecutor.binaryMessenger,
            "ci.esystemchurch.esystem_church/television_intelligente"
        ).setMethodCallHandler(this)
        try {
            CastContext.getSharedInstance(context).sessionManager
                .addSessionManagerListener(ecouteSession, CastSession::class.java)
        } catch (_: Exception) {
            // État indisponible renvoyé honnêtement à Dart.
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "etat" -> result.success(etat())
                "rechercher" -> rechercher(result)
                "connecter" -> connecter(call.argument<String>("id") ?: "", result)
                "envoyer" -> envoyer(call, result)
                "pauseLecture" -> pauseLecture(
                    call.argument<Boolean>("pause") ?: true,
                    result
                )
                "volume" -> volume(call.argument<Int>("valeur") ?: 40, result)
                "deconnecter" -> deconnecter(false, result)
                "revoquer" -> deconnecter(true, result)
                "verrouMulticast" -> verrouMulticast(
                    call.argument<Boolean>("actif") ?: false,
                    result
                )
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("television", messageSur(e), null)
        }
    }

    private fun verrouMulticast(actif: Boolean, result: MethodChannel.Result) {
        if (actif) {
            if (verrouMulticast?.isHeld != true) {
                val wifi = context.applicationContext
                    .getSystemService(Context.WIFI_SERVICE) as WifiManager
                verrouMulticast = wifi.createMulticastLock(
                    "e-system-church-television"
                ).apply {
                    setReferenceCounted(false)
                    acquire()
                }
            }
        } else if (verrouMulticast?.isHeld == true) {
            verrouMulticast?.release()
        }
        result.success(null)
    }

    private fun castContext(): CastContext? = try {
        CastContext.getSharedInstance(context)
    } catch (_: Exception) {
        null
    }

    private fun session(): CastSession? =
        castContext()?.sessionManager?.currentCastSession

    private fun etat(session: CastSession? = session()): Map<String, Any?> {
        val cast = castContext()
        if (cast == null) {
            return mapOf(
                "disponible" to false,
                "raison" to "Google Cast indisponible sur cet appareil.",
                "connectee" to false
            )
        }
        val appareil = session?.castDevice
        val client = session?.remoteMediaClient
        return mapOf(
            "disponible" to true,
            "raison" to "",
            "connectee" to (session?.isConnected == true),
            "television_id" to (appareil?.deviceId ?: ""),
            "television_nom" to (appareil?.friendlyName ?: ""),
            "lecture" to (client?.isPlaying == true),
            "volume" to session?.let { (it.volume * 100).toInt().coerceIn(0, 100) }
        )
    }

    private fun appareil(route: MediaRouter.RouteInfo): CastDevice? = try {
        CastDevice.getFromBundle(route.extras)
    } catch (_: Exception) {
        null
    }

    private fun identifiant(route: MediaRouter.RouteInfo): String =
        appareil(route)?.deviceId?.takeIf { it.isNotBlank() } ?: route.id

    private fun routes(): List<MediaRouter.RouteInfo> {
        val routeur = MediaRouter.getInstance(context)
        return routeur.routes.filter { route ->
            !route.isDefault &&
                route.isEnabled &&
                route.playbackType == MediaRouter.RouteInfo.PLAYBACK_TYPE_REMOTE &&
                route.matchesSelector(selecteur)
        }.distinctBy { identifiant(it) }
    }

    private fun rechercher(result: MethodChannel.Result) {
        if (castContext() == null) {
            result.success(emptyList<Map<String, Any?>>())
            return
        }
        val routeur = MediaRouter.getInstance(context)
        val rappel = object : MediaRouter.Callback() {}
        routeur.addCallback(
            selecteur,
            rappel,
            MediaRouter.CALLBACK_FLAG_REQUEST_DISCOVERY
        )
        principal.postDelayed({
            try {
                val trouvees = routes().map { route ->
                    val appareil = appareil(route)
                    mapOf<String, Any?>(
                        "id" to identifiant(route),
                        "nom" to (appareil?.friendlyName ?: route.name),
                        "description" to (
                            appareil?.modelName
                                ?: route.description
                                ?: "Chromecast ou Android TV"
                            ),
                        "protocole" to "Chromecast",
                        "connectee" to route.isSelected,
                        "volume" to if (route.volumeMax > 0) {
                            (route.volume * 100 / route.volumeMax).coerceIn(0, 100)
                        } else {
                            null
                        }
                    )
                }
                result.success(trouvees)
            } catch (e: Exception) {
                result.error("recherche", messageSur(e), null)
            } finally {
                routeur.removeCallback(rappel)
            }
        }, 6000)
    }

    private fun connecter(id: String, result: MethodChannel.Result) {
        if (id.isBlank()) {
            result.error("television", "Choisissez d'abord une télévision.", null)
            return
        }
        val actuelle = session()
        if (actuelle?.isConnected == true &&
            actuelle.castDevice?.deviceId == id
        ) {
            result.success(etat(actuelle))
            return
        }
        val route = routes().firstOrNull {
            identifiant(it) == id || it.id == id
        }
        if (route == null) {
            result.error(
                "television",
                "Télévision introuvable. Vérifiez le même Wi-Fi.",
                null
            )
            return
        }
        if (resultatConnexion != null) {
            result.error("television", "Connexion déjà en cours.", null)
            return
        }
        resultatConnexion = result
        televisionAttendue = appareil(route)?.deviceId ?: ""
        delaiConnexion = Runnable {
            terminerConnexion(
                null,
                "Délai dépassé. Acceptez sur la télévision ou utilisez HDMI."
            )
        }
        principal.postDelayed(delaiConnexion!!, 30000)
        MediaRouter.getInstance(context).selectRoute(route)
    }

    private fun terminerConnexion(session: CastSession?, erreur: String?) {
        val result = resultatConnexion ?: return
        if (session != null &&
            televisionAttendue.isNotBlank() &&
            session.castDevice?.deviceId != televisionAttendue
        ) {
            return
        }
        resultatConnexion = null
        televisionAttendue = ""
        delaiConnexion?.let { principal.removeCallbacks(it) }
        delaiConnexion = null
        principal.post {
            if (erreur == null && session != null) {
                result.success(etat(session))
            } else {
                result.error("television", erreur ?: "Connexion impossible.", null)
            }
        }
    }

    private fun envoyer(call: MethodCall, result: MethodChannel.Result) {
        val session = session()
        val client = session?.remoteMediaClient
        if (session?.isConnected != true || client == null) {
            result.error("television", "Télévision non connectée.", null)
            return
        }
        val octets = call.argument<ByteArray>("octets")
        val mime = call.argument<String>("mime") ?: ""
        val titre = call.argument<String>("titre") ?: "e-System Church"
        if (octets == null || octets.isEmpty() || mime.isBlank()) {
            result.error("television", "Contenu télévision vide.", null)
            return
        }
        val url = serveur.publier(octets, mime)
            ?: run {
                result.error(
                    "television",
                    "Adresse Wi-Fi du téléphone introuvable.",
                    null
                )
                return
            }
        val typeMetadata = when {
            mime.startsWith("image/") -> MediaMetadata.MEDIA_TYPE_PHOTO
            mime.startsWith("video/") -> MediaMetadata.MEDIA_TYPE_MOVIE
            mime.startsWith("audio/") -> MediaMetadata.MEDIA_TYPE_MUSIC_TRACK
            else -> MediaMetadata.MEDIA_TYPE_GENERIC
        }
        val metadata = MediaMetadata(typeMetadata).apply {
            putString(MediaMetadata.KEY_TITLE, titre.take(120))
        }
        val typeFlux = if (mime.startsWith("image/")) {
            MediaInfo.STREAM_TYPE_NONE
        } else {
            MediaInfo.STREAM_TYPE_BUFFERED
        }
        val media = MediaInfo.Builder(url)
            .setStreamType(typeFlux)
            .setContentType(mime)
            .setMetadata(metadata)
            .build()
        val requete = MediaLoadRequestData.Builder()
            .setMediaInfo(media)
            .setAutoplay(true)
            .build()
        client.load(requete).setResultCallback { statut ->
            principal.post {
                if (statut.status.isSuccess) {
                    result.success(null)
                } else {
                    result.error(
                        "television",
                        "La télévision a refusé ce contenu.",
                        null
                    )
                }
            }
        }
    }

    private fun pauseLecture(pause: Boolean, result: MethodChannel.Result) {
        val client = session()?.remoteMediaClient
        if (client == null || !client.hasMediaSession()) {
            result.error("television", "Aucune lecture télévision en cours.", null)
            return
        }
        val attente = if (pause) client.pause() else client.play()
        attente.setResultCallback { statut ->
            principal.post {
                if (statut.status.isSuccess) result.success(null)
                else result.error("television", "Commande lecture refusée.", null)
            }
        }
    }

    private fun volume(valeur: Int, result: MethodChannel.Result) {
        val session = session()
        if (session?.isConnected != true) {
            result.error("television", "Télévision non connectée.", null)
            return
        }
        try {
            session.setVolume(valeur.coerceIn(0, 100) / 100.0)
            result.success(null)
        } catch (e: Exception) {
            result.error("television", messageSur(e), null)
        }
    }

    private fun deconnecter(revoquer: Boolean, result: MethodChannel.Result) {
        try {
            castContext()?.sessionManager?.endCurrentSession(revoquer)
            if (revoquer) serveur.effacer()
            result.success(null)
        } catch (e: Exception) {
            result.error("television", messageSur(e), null)
        }
    }

    private fun messageSur(e: Exception): String =
        e.message?.take(180)?.ifBlank { null }
            ?: "Commande télévision impossible."
}

/**
 * Serveur local éphémère, un seul contenu, chemin aléatoire.
 * La télévision récupère le contenu sur le même Wi-Fi.
 * Aucune écoute après révocation, aucun journal de contenu.
 */
private class ServeurContenuTelevision {
    private var socketServeur: ServerSocket? = null
    private var adresseServeur: Inet4Address? = null
    private var chemin = ""
    private var octets = ByteArray(0)
    private var mime = "application/octet-stream"
    private val aleatoire = SecureRandom()

    @Synchronized
    fun publier(nouveauxOctets: ByteArray, nouveauMime: String): String? {
        val adresse = adresseLocale() ?: return null
        octets = nouveauxOctets
        mime = nouveauMime
        val jeton = ByteArray(24).also { aleatoire.nextBytes(it) }
            .joinToString("") { "%02x".format(it) }
        chemin = "/contenu/$jeton"
        if (socketServeur == null ||
            socketServeur?.isClosed == true ||
            adresseServeur != adresse
        ) {
            try {
                socketServeur?.close()
            } catch (_: Exception) {
            }
            socketServeur = ServerSocket(0, 16, adresse)
            adresseServeur = adresse
            val serveur = socketServeur!!
            thread(name = "esystem-television", isDaemon = true) {
                while (!serveur.isClosed) {
                    try {
                        val client = serveur.accept()
                        thread(name = "esystem-television-client", isDaemon = true) {
                            servir(client)
                        }
                    } catch (_: Exception) {
                        if (serveur.isClosed) break
                    }
                }
            }
        }
        return "http://${adresse.hostAddress}:${socketServeur!!.localPort}$chemin"
    }

    @Synchronized
    fun effacer() {
        octets = ByteArray(0)
        chemin = ""
        try {
            socketServeur?.close()
        } catch (_: Exception) {
        }
        socketServeur = null
        adresseServeur = null
    }

    private fun servir(client: Socket) {
        client.use { socket ->
            socket.soTimeout = 15000
            val lecteur = BufferedReader(InputStreamReader(socket.getInputStream()))
            val ligne = lecteur.readLine()?.take(4096) ?: return
            val parties = ligne.split(" ")
            val cheminActuel: String
            val octetsActuels: ByteArray
            val mimeActuel: String
            synchronized(this) {
                cheminActuel = chemin
                octetsActuels = octets
                mimeActuel = mime
            }
            val cheminValide = parties.size >= 2 &&
                MessageDigest.isEqual(
                    parties[1].toByteArray(Charsets.US_ASCII),
                    cheminActuel.toByteArray(Charsets.US_ASCII)
                )
            if (!cheminValide || parties[0] !in setOf("GET", "HEAD")) {
                repondre(socket, 404, "Not Found", ByteArray(0), "text/plain")
                return
            }
            var plage: String? = null
            var nombreEntetes = 0
            while (true) {
                val entete = lecteur.readLine()?.take(4096) ?: break
                if (entete.isEmpty()) break
                nombreEntetes++
                if (nombreEntetes > 64) {
                    repondre(socket, 431, "Request Header Fields Too Large", ByteArray(0), "text/plain")
                    return
                }
                if (entete.startsWith("Range:", ignoreCase = true)) {
                    plage = entete.substringAfter(":").trim()
                }
            }
            val donnees: ByteArray
            val code: Int
            val statut: String
            var entetes = ""
            val correspondance = plage?.let {
                Regex("bytes=(\\d+)-(\\d*)").matchEntire(it)
            }
            if (correspondance != null && octetsActuels.isNotEmpty()) {
                val debutBrut = correspondance.groupValues[1].toLongOrNull()
                if (debutBrut == null || debutBrut >= octetsActuels.size) {
                    repondre(
                        socket,
                        416,
                        "Range Not Satisfiable",
                        ByteArray(0),
                        "text/plain",
                        0,
                        "Content-Range: bytes */${octetsActuels.size}\r\n"
                    )
                    return
                }
                val debut = debutBrut.toInt()
                val fin = correspondance.groupValues[2].toLongOrNull()
                    ?.coerceIn(debut.toLong(), (octetsActuels.size - 1).toLong())?.toInt()
                    ?: (octetsActuels.size - 1)
                donnees = octetsActuels.copyOfRange(debut, fin + 1)
                code = 206
                statut = "Partial Content"
                entetes = "Content-Range: bytes $debut-$fin/${octetsActuels.size}\r\n"
            } else {
                donnees = octetsActuels
                code = 200
                statut = "OK"
            }
            repondre(
                socket,
                code,
                statut,
                if (parties[0] == "HEAD") ByteArray(0) else donnees,
                mimeActuel,
                donnees.size,
                entetes
            )
        }
    }

    private fun repondre(
        socket: Socket,
        code: Int,
        statut: String,
        donnees: ByteArray,
        type: String,
        taille: Int = donnees.size,
        entetes: String = ""
    ) {
        val sortie = socket.getOutputStream()
        val tete = "HTTP/1.1 $code $statut\r\n" +
            "Content-Type: $type\r\n" +
            "Content-Length: $taille\r\n" +
            "Accept-Ranges: bytes\r\n" +
            "Cache-Control: no-store\r\n" +
            "Connection: close\r\n" +
            entetes +
            "\r\n"
        sortie.write(tete.toByteArray(Charsets.US_ASCII))
        sortie.write(donnees)
        sortie.flush()
    }

    private fun adresseLocale(): Inet4Address? {
        val interfaces = NetworkInterface.getNetworkInterfaces() ?: return null
        for (reseau in interfaces) {
            if (!reseau.isUp || reseau.isLoopback) continue
            for (adresse in reseau.inetAddresses) {
                if (adresse is Inet4Address &&
                    !adresse.isLoopbackAddress &&
                    adresse.isSiteLocalAddress
                ) {
                    return adresse
                }
            }
        }
        return null
    }
}
