import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var baliseEntree: BaliseEntree?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Balise entrée iBeacon, premier plan seulement.
    // CoreBluetooth ne livre pas les annonces iBeacon sur iOS,
    // CoreLocation range la balise pendant utilisation.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BaliseEntree") {
      let canal = FlutterMethodChannel(
        name: "e_system_church/balise_entree",
        binaryMessenger: registrar.messenger()
      )
      let balise = BaliseEntree()
      baliseEntree = balise
      canal.setMethodCallHandler { call, result in
        guard call.method == "chercher" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let arguments = call.arguments as? [String: Any] ?? [:]
        balise.chercher(arguments: arguments, result: result)
      }
    }
  }
}

/// Recherche iBeacon courte, après toucher du membre.
/// Aucun arrière-plan, aucune région surveillée, aucun suivi.
/// Retourne le RSSI le plus fort, nil si balise absente.
/// Le signal invite à scanner, il ne pointe jamais la présence.
final class BaliseEntree: NSObject, CLLocationManagerDelegate {
  private let gestionnaire = CLLocationManager()
  private var contrainte: CLBeaconIdentityConstraint?
  private var resultat: FlutterResult?
  private var meilleurRssi: Int?
  private var seuilRssi: Int = -75
  private var minuteur: Timer?

  override init() {
    super.init()
    gestionnaire.delegate = self
  }

  func chercher(arguments: [String: Any], result: @escaping FlutterResult) {
    guard resultat == nil else {
      result(FlutterError(code: "indisponible", message: "Recherche déjà en cours.", details: nil))
      return
    }
    guard let uuidTexte = arguments["uuid"] as? String,
      let uuid = UUID(uuidString: uuidTexte)
    else {
      result(FlutterError(code: "indisponible", message: "Balise non configurée.", details: nil))
      return
    }
    seuilRssi = arguments["seuil_rssi"] as? Int ?? -75
    let duree = arguments["duree_secondes"] as? Double ?? 8
    if let majeur = arguments["majeur"] as? Int {
      contrainte = CLBeaconIdentityConstraint(
        uuid: uuid,
        major: CLBeaconMajorValue(majeur)
      )
    } else {
      contrainte = CLBeaconIdentityConstraint(uuid: uuid)
    }
    resultat = result
    meilleurRssi = nil
    minuteur = Timer.scheduledTimer(withTimeInterval: duree, repeats: false) { [weak self] _ in
      self?.terminer()
    }
    demarrerSelonAutorisation()
  }

  private func demarrerSelonAutorisation() {
    switch gestionnaire.authorizationStatus {
    case .authorizedWhenInUse, .authorizedAlways:
      demarrer()
    case .notDetermined:
      // Pendant utilisation seulement, jamais toujours.
      gestionnaire.requestWhenInUseAuthorization()
    case .denied, .restricted:
      terminerRefus()
    @unknown default:
      terminerRefus()
    }
  }

  private func demarrer() {
    guard let contrainte = contrainte else { return }
    gestionnaire.startRangingBeacons(satisfying: contrainte)
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard resultat != nil else { return }
    demarrerSelonAutorisation()
  }

  func locationManager(
    _ manager: CLLocationManager,
    didRange beacons: [CLBeacon],
    satisfying beaconConstraint: CLBeaconIdentityConstraint
  ) {
    for balise in beacons where balise.rssi != 0 {
      if meilleurRssi == nil || balise.rssi > meilleurRssi! {
        meilleurRssi = balise.rssi
      }
    }
    if let rssi = meilleurRssi, rssi >= seuilRssi {
      terminer()
    }
  }

  func locationManager(
    _ manager: CLLocationManager,
    didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint,
    error: Error
  ) {
    terminer()
  }

  private func terminerRefus() {
    let result = resultat
    nettoyer()
    result?(
      FlutterError(
        code: "refus",
        message: "Permission refusée.",
        details: nil
      )
    )
  }

  private func terminer() {
    let result = resultat
    let rssi = meilleurRssi
    nettoyer()
    result?(rssi)
  }

  private func nettoyer() {
    if let contrainte = contrainte {
      gestionnaire.stopRangingBeacons(satisfying: contrainte)
    }
    minuteur?.invalidate()
    minuteur = nil
    contrainte = nil
    resultat = nil
    meilleurRssi = nil
  }
}
