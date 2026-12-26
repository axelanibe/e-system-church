import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
import 'config/app_theme.dart';
import 'screens/fidele_shell.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_fidele_screen.dart';
import 'screens/messagerie_liste_screen.dart';
import 'screens/activites_screen.dart';
import 'screens/plateforme_screen.dart';
import 'screens/reset_password_screen.dart';
import 'screens/cycle_eglise_screen.dart';
import 'screens/centre_accueil_screen.dart';
import 'services/api_service.dart';
import 'services/notifications_push_service.dart';
import 'services/preferences_locales.dart';
import 'services/route_fragment.dart';
import 'services/verrouillage_securite.dart';
import 'state/app_state.dart';
import 'widgets/ecran_chargement_logo.dart';
import 'widgets/verrouillage_app.dart';

/// Navigateur global : les notifications push ouvrent la messagerie
/// depuis le service, hors de tout `BuildContext` d'écran.
final _cleNavigateur = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  desactiverHistoriqueFlutter();
  // Notifications push FCM : le gestionnaire d'arrière-plan se
  // branche avant `runApp()`. Sans configuration Firebase (projet
  // `e-system-church` non fourni), il ne fait rien et le démarrage
  // continue normalement.
  await NotificationsPushService.initialiserArrierePlan();
  // Polices : embarquées dans le build (pubspec.yaml), aucun
  // téléchargement à l'exécution, le thème ne déclare que les noms.
  runApp(const EsystemApp());
}

/// Écran de messagerie à ouvrir depuis une notification push, selon le
/// rôle : la coquille fidèle sur l'onglet Messages, ou l'écran Messages
/// de l'administration. Le fil fidèle n'est pas un écran poussable seul
/// (colonne intégrée à la coquille), d'où la coquille avec l'onglet 3.
/// La T-Msg-1 (liste des conversations et écran de conversation, non
/// fusionnée) n'est pas dans cette base : quand elle atterrira, cet
/// endroit poussera l'écran de conversation avec
/// `message.conversationId` au lieu de l'écran des messages.
Widget ecranMessagesPourRole(String? role) =>
    role == 'membre'
        ? const FideleShell(ongletInitial: 3)
        : const MessagerieListeScreen();

/// Racine de l'application : charge l'état (session + réglages), puis
/// affiche l'écran de connexion ou l'accueil selon la session.
class EsystemApp extends StatelessWidget {
  const EsystemApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()..init()),
        // T12 (US15, US16) : langue des nouveaux écrans et mode économique.
        ChangeNotifierProvider(create: (_) => PreferencesLocales()..init()),
        // Lot 5 : verrouillage de sécurité par compte (code, Face ID
        // ou Empreinte selon l'appareil), chargé par VerrouillageApp
        // selon le compte connecté.
        ChangeNotifierProvider(create: (_) => VerrouillageSecurite()),
      ],
      child: Consumer2<AppState, PreferencesLocales>(
        builder: (context, state, prefs, _) {
          if (!state.initialized) {
            // Entrée : animation du logo pro pendant le chargement
            // de l'état (lot 6), statique si les animations sont
            // réduites sur le téléphone.
            return const MaterialApp(
              debugShowCheckedModeBanner: false,
              home: EcranChargementLogo(),
            );
          }
          if (state.deconnexionEnCours) {
            // Pile compte détruite, logo blanc, accueil ensuite.
            // Aucun écran gris, aucun retour, aucune actualisation.
            return const MaterialApp(
              debugShowCheckedModeBanner: false,
              home: EcranChargementLogo(),
            );
          }
          // Écran d'accueil selon la session : fidèle (rôle `membre`) ou
          // administration. Sur le web, un lien `?token=` (réinitialisation
          // ou invitation) ouvre directement l'écran de mot de passe.
          Widget home;
          final accueilQr = kIsWeb ? Uri.base.queryParameters['accueil'] : null;
          final tokenLien = kIsWeb ? Uri.base.queryParameters['token'] : null;
          final segmentsBruts =
              kIsWeb ? Uri.base.pathSegments : const <String>[];
          final segmentsLien =
              segmentsBruts.isNotEmpty && segmentsBruts.first == 'app'
                  ? segmentsBruts.skip(1).toList()
                  : segmentsBruts;
          if (Uri.base.path.contains('contester-suppression') &&
              tokenLien != null &&
              tokenLien.isNotEmpty) {
            home = ContestationSuppressionScreen(token: tokenLien);
          } else if (accueilQr != null && accueilQr.isNotEmpty) {
            home = CentreAccueilPublicScreen(jeton: accueilQr);
          } else if (segmentsLien.length >= 2 && segmentsLien.first == 'i') {
            home = RegisterFideleScreen(
              invitationCode: segmentsLien[1].toUpperCase(),
            );
          } else if (tokenLien != null && tokenLien.isNotEmpty) {
            final mode =
                Uri.base.path.contains('initialiser')
                    ? ResetMode.initialisation
                    : ResetMode.reinitialisation;
            home = ResetPasswordScreen(initialToken: tokenLien, mode: mode);
          } else if (!state.isLoggedIn) {
            home = const LoginScreen();
          } else {
            // Connexion Plateforme (admin ou aide) : l'écran Plateforme
            // directement, jamais une église. Coquille fidèle (tranche
            // P1) : le fidèle a sa propre navigation, sans passer par
            // l'espace admin. Les périmètres sont étanches : l'espace
            // fidèle ne s'ouvre pas depuis l'admin.
            home =
                state.isPlateforme
                    ? const PlateformeScreen()
                    : state.isMembre
                    ? const FideleShell()
                    : const HomeScreen();
          }
          return PontNotificationsPush(
            child: MaterialApp(
              title: AppConfig.appName,
              debugShowCheckedModeBanner: false,
              navigatorKey: _cleNavigateur,
              theme: AppTheme.themePourFacteur(prefs.facteurTailleTexte),
              // Taille du texte : le facteur choisi multiplie toutes les
              // tailles de texte, y compris celles écrites en dur dans
              // les écrans. Il multiplie l'échelle du système (réglage
              // d'accessibilité du téléphone), il ne la remplace pas.
              // L'échelle du système est lue sans son API dépréciée :
              // scale(16) / 16 donne son facteur effectif.
              builder: (context, child) {
                final echelleSysteme =
                    MediaQuery.textScalerOf(context).scale(16) / 16;
                return MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(
                      echelleSysteme * prefs.facteurTailleTexte,
                    ),
                  ),
                  // Lot 5 : couverture de verrouillage et masque
                  // d'aperçu au-dessus de toutes les routes.
                  child: VerrouillageApp(child: child!),
                );
              },
              // T12 (US15) : la langue choisie s'applique aux nouveaux
              // écrans ; le reste de l'application reste en français.
              locale: Locale(prefs.langueInterface),
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('fr'), Locale('en')],
              home: home,
            ),
          );
        },
      ),
    );
  }
}

/// Branchement des notifications push FCM (tranche push FCM) : quand une
/// session de messagerie est ouverte, le service est initialisé (demande
/// d'autorisation, jeton FCM, écoutes) ; à la déconnexion, le jeton est
/// retiré avant la révocation de session (crochet
/// [AppState.onAvantDeconnexion]).
///
/// En avant-plan, le message reçu affiche une bannière avec un bouton
/// Ouvrir ; au toucher (arrière-plan ou application fermée), la
/// messagerie s'ouvre. Sans configuration Firebase, le service est
/// désactivé et ce pont ne fait rien. Les comptes Plateforme ne sont
/// pas branchés : ils n'ont pas accès à la messagerie (403, T-Msg-0).
///
/// [creerService] et [cleNavigateur] ne servent qu'aux tests.
class PontNotificationsPush extends StatefulWidget {
  const PontNotificationsPush({
    super.key,
    required this.child,
    this.creerService = NotificationsPushService.initialiser,
    this.cleNavigateur,
  });

  final Widget child;
  final Future<NotificationsPushService> Function(ApiService api) creerService;
  final GlobalKey<NavigatorState>? cleNavigateur;

  @override
  State<PontNotificationsPush> createState() => _PontNotificationsPushState();
}

class _PontNotificationsPushState extends State<PontNotificationsPush> {
  late final AppState _etat;
  NotificationsPushService? _service;
  StreamSubscription? _abonnementAvantPlan;
  StreamSubscription? _abonnementAOuvrir;
  String? _derniereOuvertureCle;
  DateTime? _derniereOuverture;

  GlobalKey<NavigatorState> get _cle => widget.cleNavigateur ?? _cleNavigateur;

  @override
  void initState() {
    super.initState();
    _etat = context.read<AppState>();
    _etat.onAvantDeconnexion =
        () => _service?.desactiver() ?? Future<void>.value();
    _etat.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    _etat.removeListener(_sync);
    _abonnementAvantPlan?.cancel();
    _abonnementAOuvrir?.cancel();
    _service?.dispose();
    super.dispose();
  }

  void _sync() {
    if (!_etat.initialized || !_etat.isLoggedIn || _etat.isPlateforme) {
      if (_service != null) {
        final service = _service;
        _service = null;
        _abonnementAvantPlan?.cancel();
        _abonnementAOuvrir?.cancel();
        _abonnementAvantPlan = null;
        _abonnementAOuvrir = null;
        unawaited(service?.desactiver());
      }
      return;
    }
    if (_service != null) return;
    unawaited(_initialiser());
  }

  Future<void> _initialiser() async {
    final service = await widget.creerService(_etat.api);
    if (!mounted || !_etat.isLoggedIn || _etat.isPlateforme) {
      await service.dispose();
      return;
    }
    _service = service;
    _abonnementAvantPlan = service.enAvantPlan.listen(_afficherBanniere);
    _abonnementAOuvrir = service.aOuvrir.listen(_ouvrirMessage);
    final initial = service.prendreMessageInitial();
    if (initial != null) _ouvrirMessage(initial);
  }

  void _afficherBanniere(PushMessageRecue message) {
    final context = _cle.currentContext;
    if (context == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.titre ?? 'Notification',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (message.corps != null && message.corps!.isNotEmpty)
              Text(message.corps!),
          ],
        ),
        action: SnackBarAction(
          label: 'Ouvrir',
          onPressed: () => _ouvrirMessage(message),
        ),
        duration: const Duration(seconds: 6),
      ),
    );
  }

  void _ouvrirMessage(PushMessageRecue message) {
    final navigateur = _cle.currentState;
    if (navigateur == null || !mounted) return;
    final maintenant = DateTime.now();
    final cle =
        message.activiteId != null
            ? 'activite:${message.activiteId}'
            : message.conversationId != null
            ? 'conversation:${message.conversationId}'
            : null;
    if (cle != null &&
        cle == _derniereOuvertureCle &&
        _derniereOuverture != null &&
        maintenant.difference(_derniereOuverture!).inSeconds < 5) {
      return;
    }
    _derniereOuvertureCle = cle;
    _derniereOuverture = maintenant;
    final activiteId = message.activiteId;
    if (activiteId != null &&
        (message.type == 'activite_publiee' ||
            message.type == 'activite_modifiee')) {
      navigateur.push(
        MaterialPageRoute(
          builder: (_) => ActiviteNotificationScreen(activiteId: activiteId),
        ),
      );
      return;
    }
    navigateur.push(
      MaterialPageRoute(builder: (_) => ecranMessagesPourRole(_etat.role)),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
