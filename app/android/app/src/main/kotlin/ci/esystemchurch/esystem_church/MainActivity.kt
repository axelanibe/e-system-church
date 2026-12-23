package ci.esystemchurch.esystem_church

import android.Manifest
import android.content.pm.PackageManager
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var canalWifiDirect: MethodChannel.Result? = null
    private var bienvenueArrierePlan: BienvenueArrierePlanPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TelevisionIntelligentePlugin(applicationContext)
            .enregistrer(flutterEngine)
        bienvenueArrierePlan = BienvenueArrierePlanPlugin(this).also {
            it.enregistrer(flutterEngine)
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ci.esystemchurch/wifi_direct"
        ).setMethodCallHandler { appel, resultat ->
            when (appel.method) {
                "creerGroupe" -> creerGroupeWifiDirect(resultat)
                "retirerGroupe" -> retirerGroupeWifiDirect(resultat)
                else -> resultat.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra("bienvenue_eglise_id")?.let {
            BienvenueArrierePlanStore.sauverEnAttente(this, it)
        }
    }

    private fun permissionWifiDirect(): String =
        if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.NEARBY_WIFI_DEVICES
        } else {
            Manifest.permission.ACCESS_FINE_LOCATION
        }

    private fun creerGroupeWifiDirect(resultat: MethodChannel.Result) {
        val permission = permissionWifiDirect()
        if (ContextCompat.checkSelfPermission(this, permission) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            canalWifiDirect = resultat
            ActivityCompat.requestPermissions(this, arrayOf(permission), 47821)
            return
        }
        demarrerGroupeWifiDirect(resultat)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (bienvenueArrierePlan?.onRequestPermissionsResult(requestCode) == true) return
        if (requestCode != 47821) return
        val resultat = canalWifiDirect ?: return
        canalWifiDirect = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            demarrerGroupeWifiDirect(resultat)
        } else {
            resultat.error("permission_refusee", "Permission Wi-Fi Direct refusée.", null)
        }
    }

    private fun demarrerGroupeWifiDirect(resultat: MethodChannel.Result) {
        val manager = getSystemService(WIFI_P2P_SERVICE) as? WifiP2pManager
        if (manager == null) {
            resultat.error("indisponible", "Wi-Fi Direct indisponible.", null)
            return
        }
        val canal = manager.initialize(this, mainLooper, null)
        manager.createGroup(canal, object : WifiP2pManager.ActionListener {
            override fun onSuccess() {
                manager.requestGroupInfo(canal) { groupe ->
                    resultat.success(
                        mapOf(
                            "nom" to (groupe?.networkName ?: ""),
                            "phrase" to (groupe?.passphrase ?: ""),
                            "adresse" to "192.168.49.1"
                        )
                    )
                }
            }

            override fun onFailure(raison: Int) {
                resultat.error("echec", "Groupe Wi-Fi Direct refusé, code $raison.", null)
            }
        })
    }

    private fun retirerGroupeWifiDirect(resultat: MethodChannel.Result) {
        val manager = getSystemService(WIFI_P2P_SERVICE) as? WifiP2pManager
        if (manager == null) {
            resultat.success(false)
            return
        }
        val canal = manager.initialize(this, mainLooper, null)
        manager.removeGroup(canal, object : WifiP2pManager.ActionListener {
            override fun onSuccess() = resultat.success(true)
            override fun onFailure(raison: Int) = resultat.success(false)
        })
    }
}
