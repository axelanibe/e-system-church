package ci.esystemchurch.esystem_church

import android.content.Context
import com.google.android.gms.cast.CastMediaControlIntent
import com.google.android.gms.cast.LaunchOptions
import com.google.android.gms.cast.framework.CastOptions
import com.google.android.gms.cast.framework.OptionsProvider
import com.google.android.gms.cast.framework.SessionProvider

/**
 * Récepteur média par défaut Google Cast.
 * Aucun compte développeur Cast ni récepteur personnalisé requis.
 * Chromecast et Android TV compatibles seulement.
 */
class CastOptionsProvider : OptionsProvider {
    override fun getCastOptions(context: Context): CastOptions {
        val lancement = LaunchOptions.Builder()
            .setAndroidReceiverCompatible(true)
            .build()
        return CastOptions.Builder()
            .setReceiverApplicationId(
                CastMediaControlIntent.DEFAULT_MEDIA_RECEIVER_APPLICATION_ID
            )
            .setLaunchOptions(lancement)
            .build()
    }

    override fun getAdditionalSessionProviders(
        context: Context
    ): List<SessionProvider>? = null
}
