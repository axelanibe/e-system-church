package ci.esystemchurch.esystem_church

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TelevisionIntelligentePlugin(applicationContext)
            .enregistrer(flutterEngine)
    }
}
