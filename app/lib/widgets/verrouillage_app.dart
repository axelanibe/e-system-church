import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../screens/verrouillage_screen.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import 'logo_app.dart';

/// Enveloppe de verrouillage autour de toute l'application (lot 5).
///
/// Elle suit le compte connecté : configuration propre à chaque
/// compte, membre, admin d'église et plateforme. À l'ouverture avec
/// une session restaurée, l'application démarre verrouillée si le
/// verrouillage est actif. Après une connexion fraîche, pas de
/// reverrouillage, la personne vient de saisir son mot de passe.
///
/// Cycle de vie : dès que l'application devient inactive, cachée ou
/// en arrière-plan, un écran blanc au logo couvre le contenu, pour
/// l'aperçu du sélecteur d'applications comme pour un regard par
/// dessus l'épaule, dans la limite de ce que chaque plateforme
/// laisse dessiner avant la capture de l'aperçu. Au retour, si le
/// délai choisi est écoulé depuis le passage en arrière-plan,
/// l'écran de verrouillage demande le code, Face ID ou Empreinte
/// selon le choix et la disponibilité réelle, avec le mot de passe
/// du compte en secours.
class VerrouillageApp extends StatefulWidget {
  const VerrouillageApp({super.key, required this.child});

  final Widget child;

  @override
  State<VerrouillageApp> createState() => _VerrouillageAppState();
}

class _VerrouillageAppState extends State<VerrouillageApp>
    with WidgetsBindingObserver {
  AppState? _etat;
  VerrouillageSecurite? _service;
  String? _dernierCompteId;
  bool _premierChargement = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final etat = context.read<AppState>();
    final service = context.read<VerrouillageSecurite>();
    if (!identical(etat, _etat)) {
      _etat?.removeListener(_synchroniserCompte);
      _etat = etat;
      etat.addListener(_synchroniserCompte);
    }
    _service = service;
    _synchroniserCompte();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _etat?.removeListener(_synchroniserCompte);
    super.dispose();
  }

  void _synchroniserCompte() {
    final etat = _etat;
    final service = _service;
    if (etat == null || service == null || !etat.initialized) return;
    final compteId = etat.isLoggedIn ? etat.user?.id : null;
    if (compteId == _dernierCompteId && service.charge) return;
    // Première synchronisation avec une session déjà là : ouverture
    // de l'application, verrouillage immédiat si actif. Les
    // suivantes sont des connexions fraîches ou des déconnexions.
    final sessionRestauree = _premierChargement;
    _premierChargement = false;
    _dernierCompteId = compteId;
    service.chargerPourCompte(compteId, sessionRestauree: sessionRestauree);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    final service = _service;
    if (service == null) return;
    switch (etat) {
      case AppLifecycleState.inactive:
        service.surMasquage(arrierePlan: false);
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        service.surMasquage(arrierePlan: true);
      case AppLifecycleState.resumed:
        service.surRetour();
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VerrouillageSecurite>();
    final etat = context.watch<AppState>();
    final connecte = etat.initialized && etat.isLoggedIn;
    return Stack(
      children: [
        widget.child,
        if (connecte && service.masqueApercu && !service.verrouille)
          const Positioned.fill(child: _EcranApercuMasque()),
        if (connecte && service.verrouille)
          Positioned.fill(
            child: EcranVerrouillage(
              service: service,
              onDeverrouille: service.deverrouiller,
            ),
          ),
      ],
    );
  }
}

/// Couverture de l'aperçu : blanc pur et logo, aucun contenu.
class _EcranApercuMasque extends StatelessWidget {
  const _EcranApercuMasque();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: PaletteEsc.blanc,
      child: Center(child: LogoApp(taille: 72)),
    );
  }
}
