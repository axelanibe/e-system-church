import AVKit
import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var baliseEntree: BaliseEntree?
  private var selecteurAirPlay: AVRoutePickerView?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "TelevisionIntelligente"
    ) {
      let canal = FlutterMethodChannel(
        name: "ci.esystemchurch.esystem_church/television_intelligente",
        binaryMessenger: registrar.messenger()
      )
      canal.setMethodCallHandler { [weak self] call, result in
        guard call.method == "ouvrirAirPlay" else {
          result(FlutterMethodNotImplemented)
          return
        }
        self?.ouvrirAirPlay(result: result)
      }
    }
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
  private func ouvrirAirPlay(result: @escaping FlutterResult) {
    DispatchQueue.main.async { [weak self] in
      guard let self,
        let fenetre = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow }),
        let vue = fenetre.rootViewController?.view
      else {
        result(
          FlutterError(
            code: "indisponible",
            message: "Sélecteur AirPlay indisponible. Utilisez la régie HDMI.",
            details: nil
          )
        )
        return
      }
      let selecteur = AVRoutePickerView(
        frame: CGRect(x: 0, y: 0, width: 44, height: 44)
      )
      selecteur.prioritizesVideoDevices = true
      selecteur.alpha = 0.01
      vue.addSubview(selecteur)
      self.selecteurAirPlay = selecteur
      func bouton(dans vue: UIView) -> UIButton? {
        if let bouton = vue as? UIButton {
          return bouton
        }
        for sousVue in vue.subviews {
          if let bouton = bouton(dans: sousVue) {
            return bouton
          }
        }
        return nil
      }
      guard let bouton = bouton(dans: selecteur) else {
        selecteur.removeFromSuperview()
        self.selecteurAirPlay = nil
        result(
          FlutterError(
            code: "indisponible",
            message: "Sélecteur AirPlay indisponible. Utilisez la régie HDMI.",
            details: nil
          )
        )
        return
      }
      bouton.sendActions(for: .touchUpInside)
      result(nil)
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
        selecteur.removeFromSuperview()
        if self?.selecteurAirPlay === selecteur {
          self?.selecteurAirPlay = nil
        }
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
