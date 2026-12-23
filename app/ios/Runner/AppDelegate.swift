import AVKit
import CoreLocation
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var baliseEntree: BaliseEntree?
  private var bienvenueArrierePlan: BienvenueArrierePlan?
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
    if let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "BienvenueArrierePlan"
    ) {
      let canal = FlutterMethodChannel(
        name: "ci.esystemchurch.esystem_church/bienvenue_arriere_plan",
        binaryMessenger: registrar.messenger()
      )
      let bienvenue = BienvenueArrierePlan()
      bienvenueArrierePlan = bienvenue
      bienvenue.enregistrer(canal: canal)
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

/// Bienvenue automatique consentie, régions CoreLocation.
/// Vingt zones maximum, notification locale, aucun suivi continu.
final class BienvenueArrierePlan: NSObject, CLLocationManagerDelegate,
  UNUserNotificationCenterDelegate
{
  private let gestionnaire = CLLocationManager()
  private var resultat: FlutterResult?
  private var zonesEnAttente: [[String: Any]] = []
  private var egliseEnAttente: String?
  private weak var delegueNotificationsPrecedent:
    UNUserNotificationCenterDelegate?
  private var notificationsAutorisees = false

  override init() {
    super.init()
    gestionnaire.delegate = self
    let centre = UNUserNotificationCenter.current()
    if centre.delegate !== self {
      delegueNotificationsPrecedent = centre.delegate
      centre.delegate = self
    }
    centre.getNotificationSettings { [weak self] reglages in
      self?.notificationsAutorisees =
        reglages.authorizationStatus == .authorized
        || reglages.authorizationStatus == .provisional
        || reglages.authorizationStatus == .ephemeral
    }
  }

  func enregistrer(canal: FlutterMethodChannel) {
    canal.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "indisponible", message: "Indisponible.", details: nil))
        return
      }
      switch call.method {
      case "statut":
        result(self.statut())
      case "activer":
        let arguments = call.arguments as? [String: Any] ?? [:]
        self.zonesEnAttente = Array(
          (arguments["zones"] as? [[String: Any]] ?? []).prefix(20)
        )
        self.resultat = result
        self.demanderPermissions()
      case "desactiver":
        for region in self.gestionnaire.monitoredRegions
        where region.identifier.hasPrefix("bienvenue:") {
          self.gestionnaire.stopMonitoring(for: region)
        }
        UserDefaults.standard.removeObject(forKey: "bienvenue_zones")
        result(self.statut())
      case "egliseNotificationEnAttente":
        let valeur = self.egliseEnAttente
          ?? UserDefaults.standard.string(forKey: "bienvenue_notification")
        self.egliseEnAttente = nil
        UserDefaults.standard.removeObject(forKey: "bienvenue_notification")
        result(valeur)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func statut(message: String = "") -> [String: Any] {
    let zones = gestionnaire.monitoredRegions.filter {
      $0.identifier.hasPrefix("bienvenue:")
    }
    return [
      "supporte": true,
      "actif": !zones.isEmpty,
      "permission_arriere_plan":
        gestionnaire.authorizationStatus == .authorizedAlways,
      "permission_notifications": notificationsAutorisees,
      "zones": zones.count,
      "message": message,
    ]
  }

  private func demanderPermissions() {
    switch gestionnaire.authorizationStatus {
    case .notDetermined:
      gestionnaire.requestWhenInUseAuthorization()
    case .authorizedWhenInUse:
      gestionnaire.requestAlwaysAuthorization()
      // iOS peut garder When In Use, réponse après changement ou délai.
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
        guard let self, self.resultat != nil else { return }
        if self.gestionnaire.authorizationStatus == .authorizedAlways {
          self.demanderNotifications()
        } else {
          self.terminer(message: "Choisissez Toujours dans les réglages iOS.")
        }
      }
    case .authorizedAlways:
      demanderNotifications()
    case .denied, .restricted:
      terminer(message: "Localisation refusée dans les réglages iOS.")
    @unknown default:
      terminer(message: "Localisation indisponible.")
    }
  }

  private func demanderNotifications() {
    UNUserNotificationCenter.current().requestAuthorization(
      options: [.alert, .sound, .badge]
    ) { [weak self] autorise, _ in
      DispatchQueue.main.async {
        self?.notificationsAutorisees = autorise
        self?.enregistrerZones()
      }
    }
  }

  private func enregistrerZones() {
    guard !zonesEnAttente.isEmpty else {
      terminer(message: "Aucune zone confirmée.")
      return
    }
    for region in gestionnaire.monitoredRegions
    where region.identifier.hasPrefix("bienvenue:") {
      gestionnaire.stopMonitoring(for: region)
    }
    var noms: [String: String] = [:]
    for zone in zonesEnAttente {
      guard let id = zone["eglise_id"] as? String,
        let latitude = zone["latitude"] as? Double,
        let longitude = zone["longitude"] as? Double
      else { continue }
      let rayon = min(max(zone["rayon_metres"] as? Double ?? 150, 100), 400)
      let region = CLCircularRegion(
        center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
        radius: rayon,
        identifier: "bienvenue:\(id)"
      )
      region.notifyOnEntry = true
      region.notifyOnExit = false
      gestionnaire.startMonitoring(for: region)
      noms[id] = zone["nom"] as? String ?? ""
    }
    UserDefaults.standard.set(noms, forKey: "bienvenue_zones")
    terminer()
  }

  private func terminer(message: String = "") {
    let result = resultat
    resultat = nil
    result?(statut(message: message))
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard resultat != nil else { return }
    if manager.authorizationStatus == .authorizedAlways {
      demanderNotifications()
    } else if manager.authorizationStatus == .authorizedWhenInUse {
      demanderPermissions()
    } else if manager.authorizationStatus == .denied
      || manager.authorizationStatus == .restricted
    {
      terminer(message: "Localisation refusée dans les réglages iOS.")
    }
  }

  func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
    guard region.identifier.hasPrefix("bienvenue:") else { return }
    let egliseId = String(region.identifier.dropFirst("bienvenue:".count))
    let noms = UserDefaults.standard.dictionary(forKey: "bienvenue_zones")
      as? [String: String] ?? [:]
    let contenu = UNMutableNotificationContent()
    contenu.title = "Bienvenue dans la maison du Seigneur."
    contenu.body = noms[egliseId] ?? ""
    contenu.sound = .default
    contenu.userInfo = ["bienvenue_eglise_id": egliseId]
    let demande = UNNotificationRequest(
      identifier: "bienvenue-\(egliseId)-\(Date().timeIntervalSince1970)",
      content: contenu,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(demande)
  }

  func locationManager(
    _ manager: CLLocationManager,
    monitoringDidFailFor region: CLRegion?,
    withError error: Error
  ) {
    if resultat != nil {
      terminer(message: "Géofence refusée par iOS.")
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let egliseId = response.notification.request.content.userInfo[
      "bienvenue_eglise_id"
    ] as? String {
      egliseEnAttente = egliseId
      UserDefaults.standard.set(egliseId, forKey: "bienvenue_notification")
      completionHandler()
    } else if let precedent = delegueNotificationsPrecedent,
      precedent.responds(
        to: #selector(
          UNUserNotificationCenterDelegate.userNotificationCenter(
            _:didReceive:withCompletionHandler:)))
    {
      precedent.userNotificationCenter?(
        center, didReceive: response, withCompletionHandler: completionHandler)
    } else {
      completionHandler()
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (
      UNNotificationPresentationOptions
    ) -> Void
  ) {
    if notification.request.content.userInfo["bienvenue_eglise_id"] != nil {
      completionHandler([.banner, .sound])
    } else if let precedent = delegueNotificationsPrecedent,
      precedent.responds(
        to: #selector(
          UNUserNotificationCenterDelegate.userNotificationCenter(
            _:willPresent:withCompletionHandler:)))
    {
      precedent.userNotificationCenter?(
        center, willPresent: notification,
        withCompletionHandler: completionHandler)
    } else {
      completionHandler([.banner, .sound])
    }
  }
}
