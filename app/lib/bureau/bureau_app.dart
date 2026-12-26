import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../maquette/rapport_verrouille_maquette.dart';
import '../screens/import_general_screen.dart';
import '../screens/personnel_paie_screen.dart';
import '../screens/centre_accueil_screen.dart';
import '../screens/projection_tablette_screen.dart';
import '../models/sycebnl.dart';
import '../models/depot_sycebnl.dart';
import '../models/cultes.dart';
import '../models/qr_presence.dart';
import '../services/api_service.dart';
import '../services/impression_pdf.dart';
import '../services/langue_installation.dart';
import '../services/langues_logiciel.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../widgets/drapeau_pays.dart';
import '../widgets/reglages_presence_invitation.dart';
import '../utils/format.dart';
import '../utils/modeles_financiers.dart';
import '../utils/qr_carte.dart';
import '../utils/sycebnl_excel.dart';
import 'bureau_brouillons.dart';
import 'bureau_comptabilite_mondiale.dart';
import 'bureau_certificats_pdf.dart';
import 'bureau_lot4_ecrans.dart';
import 'bureau_mise_a_jour.dart';
import 'bureau_pdf.dart';
import 'bureau_modele.dart';
import 'bureau_reference_bible_champ.dart';
import 'bureau_source.dart';
import 'bureau_synchro.dart';

part 'bureau_lot2_ecrans.dart';
part 'bureau_lot3_ecrans.dart';
part 'bureau_lot5_ecrans.dart';
part 'bureau_qr_presence.dart';
part 'bureau_18_ecrans.dart';
part 'bureau_certificats.dart';

/// Échelle typographique unique logiciel.
/// Titres 24 20 18 16, corps 14 13, boutons 13, chiffres 20 18, aide 12 11.
/// Projection télévision et certificats gardent échelle documentaire propre.
abstract final class BureauTypographie {
  static const titreEcran = 24.0;
  static const titreSection = 20.0;
  static const titreCarte = 18.0;
  static const sousTitre = 16.0;
  static const corpsFort = 14.0;
  static const corps = 13.0;
  static const bouton = 13.0;
  static const chiffre = 20.0;
  static const aide = 12.0;
  static const mention = 11.0;
}

/// Couleurs identité e-System Church, logiciel ordinateur.
/// Logo pro approuvé intact, aucune copie de marque tierce.
abstract final class BureauCouleurs {
  static const fond = Color(0xFFEEF3F9);
  static const fondDoux = Color(0xFFF4F7FC);
  static const texte = Color(0xFF0D1B2E);
  static const attenue = Color(0xFF5A6B84);
  static const bordure = Color(0xFFD9E2F0);
  static const bleu = Color(0xFF1463D8);
  static const bleuFonce = Color(0xFF0F4FA8);
  static const bleuDoux = Color(0xFFE8F1FF);
  static const nuit1 = Color(0xFF0B1F3A);
  static const nuit2 = Color(0xFF10294D);
  static const navTexte = Color(0xFFC7D7F2);
  static const navGroupe = Color(0xFF8FA8CC);
  static const vert = Color(0xFF0B8A5F);
  static const rouge = Color(0xFFD92D20);
  static const bleuClair = Color(0xFF7FB2FF);
}

/// Racine du logiciel ordinateur. Entrée distincte du mobile.
/// Même compte église, même API, mêmes données.
/// Vrai tableau de bord bureau : barre haute unique 52 px,
/// navigation latérale 236 px repliable, colonne principale,
/// rail droit, pied d'état 28 px. Jamais un écran téléphone
/// ou tablette étiré, aucune deuxième rangée de boutons.
ThemeData get _themeBureau => ThemeData(
  useMaterial3: true,
  fontFamily: 'Inter',
  scaffoldBackgroundColor: BureauCouleurs.fond,
  // Palette maquette explicite, bleu nuit blanc bleu action.
  // Aucun violet, le schéma par graine en générait en pastilles.
  colorScheme: const ColorScheme.light(
    primary: BureauCouleurs.bleu,
    onPrimary: Colors.white,
    primaryContainer: BureauCouleurs.bleuDoux,
    onPrimaryContainer: BureauCouleurs.bleuFonce,
    secondary: BureauCouleurs.bleuFonce,
    onSecondary: Colors.white,
    secondaryContainer: BureauCouleurs.bleuDoux,
    onSecondaryContainer: BureauCouleurs.bleuFonce,
    tertiary: BureauCouleurs.bleuClair,
    onTertiary: Colors.white,
    tertiaryContainer: BureauCouleurs.bleuDoux,
    onTertiaryContainer: BureauCouleurs.texte,
    surface: Colors.white,
    onSurface: BureauCouleurs.texte,
    onSurfaceVariant: BureauCouleurs.attenue,
    outline: BureauCouleurs.bordure,
    outlineVariant: BureauCouleurs.bordure,
    error: BureauCouleurs.rouge,
    onError: Colors.white,
  ),
  focusColor: BureauCouleurs.bleuDoux,
  textTheme: const TextTheme(
    displaySmall: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.titreEcran,
      height: 1.2,
      fontWeight: FontWeight.w800,
      color: BureauCouleurs.texte,
    ),
    headlineSmall: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.titreSection,
      height: 1.25,
      fontWeight: FontWeight.w800,
      color: BureauCouleurs.texte,
    ),
    titleLarge: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.titreCarte,
      height: 1.3,
      fontWeight: FontWeight.w700,
      color: BureauCouleurs.texte,
    ),
    titleMedium: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.sousTitre,
      height: 1.35,
      fontWeight: FontWeight.w700,
      color: BureauCouleurs.texte,
    ),
    titleSmall: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.corpsFort,
      height: 1.35,
      fontWeight: FontWeight.w700,
      color: BureauCouleurs.texte,
    ),
    bodyLarge: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.corpsFort,
      height: 1.45,
      color: BureauCouleurs.texte,
    ),
    bodyMedium: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.corps,
      height: 1.45,
      color: BureauCouleurs.texte,
    ),
    bodySmall: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.aide,
      height: 1.4,
      color: BureauCouleurs.attenue,
    ),
    labelLarge: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.bouton,
      height: 1.3,
      fontWeight: FontWeight.w700,
    ),
    labelMedium: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.aide,
      height: 1.3,
      fontWeight: FontWeight.w600,
    ),
    labelSmall: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.mention,
      height: 1.3,
      fontWeight: FontWeight.w600,
    ),
  ),
  chipTheme: const ChipThemeData(
    backgroundColor: Colors.white,
    selectedColor: BureauCouleurs.bleuDoux,
    checkmarkColor: BureauCouleurs.bleuFonce,
    side: BorderSide(color: BureauCouleurs.bordure),
    labelStyle: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.aide,
      color: BureauCouleurs.texte,
    ),
    secondaryLabelStyle: TextStyle(
      fontFamily: 'Inter',
      fontSize: BureauTypographie.aide,
      color: BureauCouleurs.bleuFonce,
      fontWeight: FontWeight.w700,
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      foregroundColor: BureauCouleurs.bleuFonce,
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: BureauTypographie.bouton,
        fontWeight: FontWeight.w700,
        color: BureauCouleurs.bleuFonce,
      ),
      side: const BorderSide(color: BureauCouleurs.bordure),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      foregroundColor: BureauCouleurs.bleuFonce,
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: BureauTypographie.bouton,
        fontWeight: FontWeight.w700,
        color: BureauCouleurs.bleuFonce,
      ),
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      backgroundColor: BureauCouleurs.bleu,
      foregroundColor: Colors.white,
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: BureauTypographie.bouton,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: BureauCouleurs.bleu,
  ),
  scrollbarTheme: ScrollbarThemeData(
    thumbVisibility: const WidgetStatePropertyAll(true),
    trackVisibility: const WidgetStatePropertyAll(true),
    thickness: const WidgetStatePropertyAll(8),
    radius: const Radius.circular(99),
    thumbColor: WidgetStateProperty.resolveWith(
      (s) =>
          s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged)
              ? BureauCouleurs.bleu
              : BureauCouleurs.bleuClair,
    ),
    trackColor: const WidgetStatePropertyAll(BureauCouleurs.bleuDoux),
    trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
  ),
  switchTheme: SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith(
      (s) =>
          s.contains(WidgetState.selected)
              ? Colors.white
              : BureauCouleurs.attenue,
    ),
    trackColor: WidgetStateProperty.resolveWith(
      (s) =>
          s.contains(WidgetState.selected)
              ? BureauCouleurs.bleu
              : BureauCouleurs.bordure,
    ),
  ),
  checkboxTheme: CheckboxThemeData(
    fillColor: WidgetStateProperty.resolveWith(
      (s) =>
          s.contains(WidgetState.selected) ? BureauCouleurs.bleu : Colors.white,
    ),
    checkColor: const WidgetStatePropertyAll(Colors.white),
    side: const BorderSide(color: BureauCouleurs.bordure),
  ),
  radioTheme: RadioThemeData(
    fillColor: WidgetStateProperty.resolveWith(
      (s) =>
          s.contains(WidgetState.selected)
              ? BureauCouleurs.bleu
              : BureauCouleurs.attenue,
    ),
  ),
);

class BureauApp extends StatelessWidget {
  const BureauApp({super.key, this.source});

  static ThemeData get theme => _themeBureau;

  final BureauSource? source;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState(bureau: true)..init(),
      child: MaterialApp(
        title: 'e-System Church',
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: BureauRacine(source: source ?? BureauSourceApi()),
      ),
    );
  }
}

class BureauRacine extends StatelessWidget {
  const BureauRacine({super.key, required this.source});
  final BureauSource source;

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    if (!etat.initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!etat.isLoggedIn) return const BureauConnexion();
    if (!roleBureauAutorise(etat.role)) return const BureauAccesReserve();
    return BureauCoquille(source: source);
  }
}

class BureauConnexion extends StatefulWidget {
  const BureauConnexion({super.key});

  @override
  State<BureauConnexion> createState() => _BureauConnexionState();
}

class _BureauConnexionState extends State<BureauConnexion> {
  final _identifiant = TextEditingController();
  final _motDePasse = TextEditingController();
  bool _enCours = false;
  bool _visible = false;
  String? _erreur;
  bool _creation = false;
  bool _age13Plus = false;
  String _typeCompte = 'mere';
  final _nomEglise = TextEditingController();
  final _ville = TextEditingController();
  final _nomAdmin = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _identifiant.dispose();
    _motDePasse.dispose();
    _nomEglise.dispose();
    _ville.dispose();
    _nomAdmin.dispose();
    _code.dispose();
    super.dispose();
  }

  bool _connexionEnCours = false;

  Future<void> _connecter() async {
    if (_connexionEnCours) return;
    _connexionEnCours = true;
    try {
      await _connecterInterne();
    } finally {
      _connexionEnCours = false;
    }
  }

  Future<void> _connecterInterne() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await context.read<AppState>().login(
        identifiant: _identifiant.text.trim(),
        password: _motDePasse.text,
        bureau: true,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Connexion impossible. Vérifiez le réseau.');
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _creerCompte() async {
    if (!_age13Plus) {
      setState(() => _erreur = 'Compte réservé aux 13 ans et plus.');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final etat = context.read<AppState>();
      if (_typeCompte == 'fidele') {
        final r = await etat.registerMembreParCode(
          nomPrenom: _nomAdmin.text.trim(),
          email: _identifiant.text.trim(),
          password: _motDePasse.text,
          codeEglise: _code.text.trim(),
          age13Plus: _age13Plus,
        );
        if (r.auth == null && mounted) {
          setState(() => _erreur = r.message);
        }
      } else {
        await etat.register(
          churchName: _nomEglise.text.trim(),
          city: _ville.text.trim(),
          adminName: _nomAdmin.text.trim(),
          adminEmail: _identifiant.text.trim(),
          password: _motDePasse.text,
          parentCode: _typeCompte == 'annexe' ? _code.text.trim() : null,
          age13Plus: _age13Plus,
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Création impossible. Vérifiez les champs.');
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: BureauCouleurs.bordure),
            ),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset(
                    'assets/logo-e-system-pro-transparent.png',
                    height: 76,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'e-System Church',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.texte,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Connexion')),
                      ButtonSegment(
                        value: true,
                        label: Text('Créer un compte'),
                      ),
                    ],
                    selected: {_creation},
                    onSelectionChanged:
                        (v) => setState(() => _creation = v.first),
                  ),
                  if (_creation) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final t in [
                          ('mere', 'Église mère'),
                          ('annexe', 'Annexe'),
                          ('fidele', 'Fidèle'),
                        ])
                          ChoiceChip(
                            label: Text(t.$2),
                            selected: _typeCompte == t.$1,
                            onSelected:
                                (_) => setState(() => _typeCompte = t.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_typeCompte != 'fidele') ...[
                      TextField(
                        controller: _nomEglise,
                        decoration: const InputDecoration(
                          labelText: 'Nom de l’église',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _ville,
                        decoration: const InputDecoration(
                          labelText: 'Ville',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _nomAdmin,
                      decoration: InputDecoration(
                        labelText:
                            _typeCompte == 'fidele'
                                ? 'Nom complet'
                                : 'Nom administrateur',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_typeCompte != 'mere')
                      TextField(
                        controller: _code,
                        decoration: InputDecoration(
                          labelText:
                              _typeCompte == 'annexe'
                                  ? 'Code tutelle mère'
                                  : 'Code église',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    if (_typeCompte != 'mere') const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _identifiant,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'E-mail ou téléphone',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted:
                        (_) => _creation ? _creerCompte() : _connecter(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _motDePasse,
                    obscureText: !_visible,
                    decoration: InputDecoration(
                      labelText: 'Mot de passe',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: IconButton(
                        tooltip: _visible ? 'Masquer' : 'Afficher',
                        onPressed: () => setState(() => _visible = !_visible),
                        icon: Icon(
                          _visible ? Icons.visibility_off : Icons.visibility,
                        ),
                      ),
                    ),
                    onSubmitted:
                        (_) => _creation ? _creerCompte() : _connecter(),
                  ),
                  if (_creation)
                    Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        key: const Key('age_13_plus'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        tileColor: Colors.transparent,
                        value: _age13Plus,
                        onChanged:
                            (v) => setState(() => _age13Plus = v ?? false),
                        title: const Text('J’ai 13 ans ou plus'),
                      ),
                    ),
                  if (_erreur != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _erreur!,
                      style: const TextStyle(color: BureauCouleurs.rouge),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed:
                        _enCours
                            ? null
                            : (_creation ? _creerCompte : _connecter),
                    style: FilledButton.styleFrom(
                      backgroundColor: BureauCouleurs.bleu,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    child: Text(
                      _enCours
                          ? 'En cours…'
                          : (_creation ? 'Créer mon compte' : 'Se connecter'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BureauAccesReserve extends StatelessWidget {
  const BureauAccesReserve({super.key});

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    return Scaffold(
      body: Center(
        child: Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: BureauCouleurs.bordure),
          ),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_rounded,
                  size: 40,
                  color: BureauCouleurs.bleu,
                ),
                const SizedBox(height: 14),
                const Text(
                  'Accès réservé au bureau',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '${etat.roleLabel} · bureau seulement',
                  style: const TextStyle(color: BureauCouleurs.attenue),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => etat.logout(),
                  child: const Text('Se déconnecter'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Coquille bureau unique pour tous les écrans du lot 1.
/// Barre haute 52 px, navigation pleine hauteur dessous,
/// pied d'état 28 px en bas de fenêtre.
class BureauCoquille extends StatefulWidget {
  const BureauCoquille({
    super.key,
    required this.source,
    this.heureFixe,
    this.moduleInitial = BureauModule.tableauBord,
  });
  final BureauSource source;

  /// Heure figée pour les captures golden seulement.
  final DateTime? heureFixe;

  /// Module ouvert au départ, captures golden par module.
  final BureauModule moduleInitial;

  @override
  State<BureauCoquille> createState() => _BureauCoquilleState();
}

class _BureauCoquilleState extends State<BureauCoquille> {
  late BureauModule _module = widget.moduleInitial;
  String _nomCentreAccueil = '';
  bool _afficherNomCentreAccueil = false;
  String _momentCentreAccueil = '';
  MediaProjectionTablette? _mediaTablette;
  int _attenteTablette = 0;
  bool _importGeneral = false;
  bool _groupesComplet = false;
  bool _navRepliee = false;
  final _defilementNav = ScrollController();
  int _ongletTableau = 0;
  String _filtreModule = '';
  int _selection18 = 0;
  String _statutFiltre = '';
  int _ongletLot2 = 0;
  int _ongletLot3 = 0;
  int _ongletDocuments = 0;
  int? _anneeFinances;
  int _moisFinances = 0;
  int? _anneeRapport;
  BureauResumeSycebnl? _sycebnlRapport;
  bool _sycebnlEnCours = false;
  int _depotRapportVersion = 0;
  BureauDonnees _donnees = const BureauDonnees();
  bool _chargement = true;
  bool _premierChargement = true;
  Timer? _horloge;
  DateTime _maintenant = DateTime.now();
  String? _egliseChargee;
  int _generationChargement = 0;

  @override
  void initState() {
    super.initState();
    _maintenant = widget.heureFixe ?? DateTime.now();
    if (widget.heureFixe == null) {
      _horloge = Timer.periodic(const Duration(seconds: 20), (_) {
        if (mounted) setState(() => _maintenant = DateTime.now());
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _choixLanguePremierLancement();
      });
    }
  }

  /// Premier lancement, langue souhaitée préremplie depuis
  /// l'installateur, modifiable ensuite dans Paramètres.
  Future<void> _choixLanguePremierLancement() async {
    if (!mounted) return;
    final prefs = context.read<PreferencesLocales>();
    if (!prefs.initialise || prefs.langueChoisie) return;
    final installation = await langueChoisieInstallation();
    if (!mounted) return;
    await _dialogueLangue(prefs, initiale: installation ?? prefs.langue);
  }

  Future<void> _dialogueLangue(
    PreferencesLocales prefs, {
    String? initiale,
  }) async {
    var choix = initiale ?? prefs.langue;
    if (!langueLogicielConnue(choix)) choix = 'fr';
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (contexte) => StatefulBuilder(
            builder:
                (contexte, maj) => AlertDialog(
                  title: const Text('Langue souhaitée'),
                  content: SizedBox(
                    width: 360,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: choix,
                          isExpanded: true,
                          items: [
                            for (final l in languesLogiciel)
                              DropdownMenuItem(
                                value: l.$1,
                                child: Text(
                                  languesInterfacePretes.contains(l.$1)
                                      ? l.$2
                                      : '${l.$2} · traduction à charger',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) maj(() => choix = v);
                          },
                        ),
                        if (!languesInterfacePretes.contains(choix)) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'Interface pas encore traduite. Repli français affiché, aucun texte inventé.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.pop(contexte, true),
                      child: const Text('Commencer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok == true) await prefs.definirLangue(choix);
  }

  Widget _boutonLangue() {
    PreferencesLocales? prefs;
    try {
      prefs = context.read<PreferencesLocales>();
    } catch (_) {
      prefs = null;
    }
    final code = (prefs?.langue ?? 'fr').toUpperCase();
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Tooltip(
        message: 'Langue $code',
        child: OutlinedButton.icon(
          onPressed: () => _dialogueLangue(prefs ?? PreferencesLocales()),
          icon: const Icon(Icons.language_rounded, size: 16),
          label: const SizedBox.shrink(),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(36, 36),
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = context.read<AppState>().church?.id;
    if (id != null && id != _egliseChargee) {
      _egliseChargee = id;
      _charger();
    }
  }

  @override
  void dispose() {
    _horloge?.cancel();
    _defilementNav.dispose();
    super.dispose();
  }

  void _maj(VoidCallback f) => setState(f);

  Future<void> _charger() async {
    // Clics répétés, changement église, réponse ancienne ignorée.
    // Échec, anciennes données gardées, jamais roue éternelle.
    final generation = ++_generationChargement;
    if (mounted) setState(() => _chargement = true);
    try {
      final donnees = await widget.source.charger(context.read<AppState>());
      if (!mounted || generation != _generationChargement) return;
      setState(() {
        _donnees = donnees;
        _chargement = false;
        _premierChargement = false;
      });
    } catch (_) {
      if (!mounted || generation != _generationChargement) return;
      setState(() {
        _chargement = false;
        _premierChargement = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chargement interrompu. Données gardées, réessayer.'),
        ),
      );
    }
  }

  Future<void> _recherche() async {
    final module = await showDialog<BureauModule>(
      context: context,
      builder: (_) => _RechercheGlobale(source: widget.source),
    );
    if (module != null && mounted) _ouvrir(module);
  }

  void _ouvrir(BureauModule module) {
    setState(() {
      _module =
          module == BureauModule.evenements
              ? BureauModule.departements
              : module;
      _importGeneral = false;
      _groupesComplet = false;
      _filtreModule = '';
      _statutFiltre = '';
      _selection18 = 0;
      _ongletLot2 = 0;
    });
  }

  void _ouvrirImportGeneral() => setState(() {
    _importGeneral = true;
  });

  void _ouvrirParametres() => _ouvrir(BureauModule.parametres);

  Future<void> _changerEglise(String id) async {
    final etat = context.read<AppState>();
    if (id == etat.church?.id) return;
    try {
      await etat.switchChurch(id);
      _egliseChargee = null;
      if (mounted) {
        setState(() {
          _module = BureauModule.tableauBord;
          _mediaTablette = null;
          _attenteTablette = 0;
        });
        await _charger();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  String _heureDe(DateTime d) {
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${deux(d.hour)}:${deux(d.minute)}';
  }

  String get _dateCourte {
    const jours = [
      'lundi',
      'mardi',
      'mercredi',
      'jeudi',
      'vendredi',
      'samedi',
      'dimanche',
    ];
    const mois = [
      'janv.',
      'févr.',
      'mars',
      'avr.',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.',
    ];
    return '${jours[_maintenant.weekday - 1]} ${_maintenant.day} '
        '${mois[_maintenant.month - 1]} ${_maintenant.year}';
  }

  String _nombre(int valeur) {
    final chiffres = valeur.abs().toString();
    final tampon = StringBuffer(valeur < 0 ? '-' : '');
    for (var i = 0; i < chiffres.length; i++) {
      if (i > 0 && (chiffres.length - i) % 3 == 0) tampon.write(' ');
      tampon.write(chiffres[i]);
    }
    return tampon.toString();
  }

  String _perimetre(AppState etat) {
    final eglise = etat.church;
    if (eglise == null) return 'Vue : église';
    return 'Vue : ${eglise.isMere ? 'Église mère' : 'Annexe'}'
        ' · ${eglise.nomAffiche}';
  }

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    final modules = modulesPourRole(
      etat.role,
      estTutelle: etat.church?.isMere == false,
    );
    const modulesHorsNavigation = {
      BureauModule.modeCulte,
      BureauModule.enfants,
      BureauModule.centreAccueil,
      BureauModule.projectionTablette,
    };
    if (!modules.contains(_module) &&
        !modulesHorsNavigation.contains(_module)) {
      _module = BureauModule.tableauBord;
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _recherche,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _recherche,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): _charger,
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): _charger,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: BureauCouleurs.fond,
          body: LayoutBuilder(
            builder: (context, contraintes) {
              final largeur = contraintes.maxWidth;
              final compact = largeur < 1360;
              final nav = _navRepliee || largeur < 1120 ? 64.0 : 236.0;
              final marge = compact ? 16.0 : 18.0;
              const rail = 300.0;
              return Column(
                children: [
                  _barreHaute(etat, modules, compact),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _navigation(etat, modules, nav),
                        Expanded(
                          child: KeyedSubtree(
                            key: ValueKey(
                              'eglise-${etat.church?.id ?? 'sans'}',
                            ),
                            child: _contenu(etat, modules, marge, rail),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _piedEtat(etat),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Barre haute 52 nuit #0b1f3a, copie maquette.
  /// Logo, e-System Church, Logiciel bureau, bascule
  /// Mère Tutelle, recherche Ctrl K, Nouveau bleu,
  /// Sauvegardé, En ligne interrupteur hors ligne,
  /// cloche badge, avatar rôle.
  Widget _barreHaute(AppState etat, List<BureauModule> modules, bool compact) {
    final eglise = etat.church;
    final horsLigne = _donnees.horsLigne;
    final mere = eglise?.isMere ?? true;
    const blanc = Colors.white;
    // 1280x720 dpr 1,5, barre respirante, essentiel seulement.
    final petit = MediaQuery.sizeOf(context).width < 980;
    return Container(
      height: 52,
      color: BureauCouleurs.nuit1,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          InkWell(
            onTap: () => _ouvrir(BureauModule.tableauBord),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: blanc,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.all(2),
                  child: Image.asset(
                    'assets/logo-e-system-pro-transparent.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 9),
                const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'e-System Church',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: blanc,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      'Logiciel bureau',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        color: BureauCouleurs.navGroupe,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: petit ? 8 : 16),
          if (!petit)
            PopupMenuButton<String>(
              tooltip: 'Bascule Mère Tutelle, changer d’église',
              onSelected: _changerEglise,
              itemBuilder:
                  (_) => [
                    for (final m in etat.eglises)
                      PopupMenuItem(
                        value: m.church.id,
                        child: Text(
                          '${m.church.isMere ? 'Mère' : 'Tutelle'} · ${m.church.nomAffiche}',
                        ),
                      ),
                    if (_donnees.annexes.isNotEmpty) const PopupMenuDivider(),
                    for (final a in _donnees.annexes)
                      PopupMenuItem(
                        value: 'annexe:${a.titre}',
                        enabled: false,
                        child: Text('Tutelle visible · ${a.titre}'),
                      ),
                  ],
              child: Container(
                height: 34,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: BureauCouleurs.nuit2,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFF2A4A7A)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _segmentBascule('Mère', mere),
                    _segmentBascule('Tutelle', !mere),
                    if (!compact) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          eglise?.nomAffiche ?? 'Église',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: blanc,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: blanc,
                      ),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: InkWell(
                  onTap: _recherche,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: BureauCouleurs.nuit2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2A4A7A)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search_rounded,
                          size: 16,
                          color: BureauCouleurs.navGroupe,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            petit
                                ? 'Rechercher'
                                : 'Rechercher membre, acte, chant, verset',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: BureauCouleurs.navTexte,
                            ),
                          ),
                        ),
                        if (!petit)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: BureauCouleurs.nuit1,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: const Color(0xFF2A4A7A),
                              ),
                            ),
                            child: const Text(
                              'Ctrl K',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: BureauCouleurs.navTexte,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          _boutonNouveau(modules),
          if (!compact) ...[
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_done_rounded,
                  size: 16,
                  color: BureauCouleurs.navGroupe,
                ),
                const SizedBox(width: 5),
                Text(
                  _donnees.derniereSauvegarde == null
                      ? 'Sauvegardé'
                      : 'Sauvegardé ${_heureDe(_donnees.derniereSauvegarde!)}',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: BureauCouleurs.navTexte,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(width: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!petit)
                Text(
                  horsLigne ? 'Hors ligne' : 'En ligne',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: blanc,
                  ),
                ),
              Switch(
                value: !horsLigne,
                onChanged:
                    (enLigne) => setState(
                      () => _donnees = _donnees.copie(horsLigne: !enLigne),
                    ),
                activeThumbColor: blanc,
                activeTrackColor: BureauCouleurs.vert,
                inactiveThumbColor: blanc,
                inactiveTrackColor: BureauCouleurs.bleuClair,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
          IconButton(
            tooltip: 'Notifications à traiter',
            visualDensity: VisualDensity.compact,
            onPressed: _notifications,
            icon: Badge(
              isLabelVisible: _donnees.alertes > 0,
              label: Text('${_donnees.alertes}'),
              child: const Icon(
                Icons.notifications_rounded,
                size: 20,
                color: blanc,
              ),
            ),
          ),
          _menuCompte(etat),
        ],
      ),
    );
  }

  Widget _segmentBascule(String libelle, bool actif) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: actif ? BureauCouleurs.bleu : Colors.transparent,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        libelle,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: actif ? Colors.white : BureauCouleurs.navTexte,
        ),
      ),
    );
  }

  /// Bouton Nouveau unique, menu filtré par rôle.
  /// Gestion par lot annoncé, module réel ouvert, rien simulé.
  Widget _boutonNouveau(List<BureauModule> modules) {
    final actions =
        <(String, IconData, BureauModule, String)>[
          (
            'Membre',
            Icons.person_add_alt_1_rounded,
            BureauModule.membres,
            'Gestion',
          ),
          (
            'Culte et présences',
            Icons.how_to_reg_rounded,
            BureauModule.cultes,
            'Gestion',
          ),
          (
            'Visiteur',
            Icons.person_add_rounded,
            BureauModule.visiteurs,
            'Gestion',
          ),
          (
            'Écriture',
            Icons.edit_note_rounded,
            BureauModule.comptabilite,
            'Gestion',
          ),
          (
            'Événement',
            Icons.calendar_month_rounded,
            BureauModule.departements,
            'Gestion',
          ),
          (
            'Suivi pastoral',
            Icons.favorite_rounded,
            BureauModule.pastoral,
            'Gestion',
          ),
          ('Enfant', Icons.child_care_rounded, BureauModule.enfants, 'Gestion'),
          (
            'Parcours formation',
            Icons.school_rounded,
            BureauModule.formation,
            'Gestion',
          ),
          (
            'Préparation prédication',
            Icons.menu_book_rounded,
            BureauModule.predication,
            'Gestion',
          ),
          (
            'Programme louange',
            Icons.music_note_rounded,
            BureauModule.louange,
            'Gestion',
          ),
          ('Document', Icons.folder_rounded, BureauModule.documents, 'Gestion'),
          (
            'Message',
            Icons.campaign_rounded,
            BureauModule.communication,
            'Gestion',
          ),
        ].where((a) => modules.contains(a.$3)).toList();
    return PopupMenuButton<BureauModule>(
      tooltip: 'Nouveau',
      onSelected: (module) {
        if (module == BureauModule.comptabilite && _source3 != null) {
          _nouveauLot3();
        } else if (_source2 != null &&
            const {
              BureauModule.membres,
              BureauModule.cultes,
              BureauModule.visiteurs,
              BureauModule.departements,
            }.contains(module)) {
          _nouveauLot2(module);
        } else if (const {
          BureauModule.communication,
          BureauModule.documents,
          BureauModule.patrimoine,
        }.contains(module)) {
          _ouvrir(module);
          _formulaireModuleAction(module);
        } else {
          _ouvrir(module);
        }
      },
      itemBuilder:
          (_) => [
            for (final a in actions)
              PopupMenuItem(
                value: a.$3,
                height: 38,
                child: Row(
                  children: [
                    Icon(a.$2, size: 17, color: BureauCouleurs.bleu),
                    const SizedBox(width: 9),
                    Expanded(child: Text(a.$1)),
                    Text(
                      a.$4,
                      style: const TextStyle(
                        fontSize: 11,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ],
                ),
              ),
          ],
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
          color: BureauCouleurs.bleu,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 17, color: Colors.white),
            SizedBox(width: 5),
            Text(
              'Nouveau',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 3),
            Icon(Icons.expand_more_rounded, size: 16, color: Colors.white),
          ],
        ),
      ),
    );
  }

  Widget _menuCompte(AppState etat) {
    final nom = etat.user?.fullName ?? '';
    final initiales =
        nom
            .trim()
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((p) => p[0].toUpperCase())
            .join();
    return PopupMenuButton<String>(
      tooltip: 'Compte',
      onSelected: (choix) {
        if (choix == 'parametres') _ouvrirParametres();
        if (choix == 'aide') _aide();
        if (choix == 'sortie') etat.logout();
      },
      itemBuilder:
          (_) => const [
            PopupMenuItem(value: 'parametres', child: Text('Paramètres')),
            PopupMenuItem(value: 'aide', child: Text('Aide et raccourcis')),
            PopupMenuItem(value: 'sortie', child: Text('Se déconnecter')),
          ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: BureauCouleurs.bleu,
            child: Text(
              initiales.isEmpty ? '?' : initiales,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nom,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
              Text(
                etat.roleLabel,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 11,
                  color: BureauCouleurs.navGroupe,
                  height: 1.1,
                ),
              ),
            ],
          ),
          const Icon(Icons.expand_more_rounded, size: 16, color: Colors.white),
        ],
      ),
    );
  }

  /// Navigation gauche 236 #10294d, cinq groupes,
  /// vingt et une entrées défilantes, Mode Culte bas fixe,
  /// compteurs réels, défilement complet.
  Widget _navigation(
    AppState etat,
    List<BureauModule> modules,
    double largeur,
  ) {
    final repliee = largeur <= 64;
    String badge(BureauModule module) {
      if (module == BureauModule.projection && _attenteTablette > 0) {
        return _nombre(_attenteTablette);
      }
      final compteur = _donnees.compteurs[module];
      if (compteur != null &&
          const {
            BureauModule.membres,
            BureauModule.visiteurs,
            BureauModule.annexes,
          }.contains(module)) {
        return _nombre(compteur);
      }
      return '';
    }

    return Container(
      width: largeur,
      color: BureauCouleurs.nuit2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ListView(
                    controller: _defilementNav,
                    padding: const EdgeInsets.fromLTRB(8, 8, 20, 6),
                    children: [
                      for (final groupe in groupesNavigationBureau) ...[
                        if (!repliee)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 5, 10, 2),
                            child: Text(
                              groupe.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: BureauCouleurs.navGroupe,
                              ),
                            ),
                          ),
                        for (final module in modules.where(
                          (m) => m.groupe == groupe,
                        ))
                          _entreeNav(
                            icone: module.icone,
                            libelle: module.libelle,
                            actif: !_importGeneral && _module == module,
                            sousEntree: false,
                            repliee: repliee,
                            badge: badge(module),
                            verrou:
                                !accesModuleBureau(
                                  etat.role,
                                  module,
                                  estTutelle: etat.church?.isMere == false,
                                ),
                            onTap: () => _ouvrir(module),
                          ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  right: 5,
                  top: 8,
                  bottom: 8,
                  width: 8,
                  child: _barreDefilementNav(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: Tooltip(
              message: 'Mode Culte',
              child: FilledButton.icon(
                key: const ValueKey('mode-culte-bas'),
                onPressed: () => _ouvrir(BureauModule.modeCulte),
                icon: const Icon(Icons.wb_sunny_rounded, size: 17),
                label:
                    repliee
                        ? const SizedBox.shrink()
                        : const Text(
                          'Mode Culte',
                          maxLines: 1,
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      !_importGeneral && _module == BureauModule.modeCulte
                          ? BureauCouleurs.bleuFonce
                          : BureauCouleurs.bleu,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(38),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: _entreeNav(
              icone:
                  repliee
                      ? Icons.keyboard_double_arrow_right_rounded
                      : Icons.keyboard_double_arrow_left_rounded,
              libelle: repliee ? 'Déplier' : 'Replier',
              actif: false,
              sousEntree: false,
              repliee: repliee,
              onTap: () => setState(() => _navRepliee = !_navRepliee),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barreDefilementNav() {
    return AnimatedBuilder(
      animation: _defilementNav,
      builder: (context, _) {
        var fractionVisible = 1.0;
        var fractionPosition = 0.0;
        if (_defilementNav.hasClients &&
            _defilementNav.position.hasViewportDimension) {
          final position = _defilementNav.position;
          final total = position.viewportDimension + position.maxScrollExtent;
          if (total > 0) {
            fractionVisible = (position.viewportDimension / total).clamp(
              0.12,
              1.0,
            );
          }
          if (position.maxScrollExtent > 0) {
            fractionPosition = (position.pixels / position.maxScrollExtent)
                .clamp(0.0, 1.0);
          }
        }
        return GestureDetector(
          key: const ValueKey('navigation-defilement'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (details) {
            if (!_defilementNav.hasClients) return;
            final position = _defilementNav.position;
            if (position.maxScrollExtent <= 0) return;
            final hauteurPiste = context.size?.height ?? 1;
            final hauteurCurseur = hauteurPiste * fractionVisible;
            final course = (hauteurPiste - hauteurCurseur).clamp(1.0, 10000.0);
            final cible =
                position.pixels +
                details.delta.dy / course * position.maxScrollExtent;
            _defilementNav.jumpTo(cible.clamp(0.0, position.maxScrollExtent));
          },
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1D3A66),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Align(
              alignment: Alignment(0, fractionPosition * 2 - 1),
              child: FractionallySizedBox(
                heightFactor: fractionVisible,
                widthFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: BureauCouleurs.bleuClair,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _entreeNav({
    required IconData icone,
    required String libelle,
    required bool actif,
    required bool sousEntree,
    required bool repliee,
    required VoidCallback onTap,
    bool pointEtat = false,
    String badge = '',
    bool verrou = false,
  }) {
    final hauteur = sousEntree ? 23.0 : 24.0;
    final contenu = Container(
      height: hauteur,
      margin: const EdgeInsets.only(bottom: 1),
      decoration: BoxDecoration(
        color: actif ? BureauCouleurs.bleu : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment:
            repliee ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          if (!repliee) SizedBox(width: sousEntree ? 20 : 11),
          Icon(
            icone,
            size: sousEntree ? 16 : 18,
            color: actif ? Colors.white : BureauCouleurs.navTexte,
          ),
          if (!repliee) ...[
            const SizedBox(width: 9),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  libelle,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: sousEntree ? 11.5 : 13,
                    color: actif ? Colors.white : BureauCouleurs.navTexte,
                    fontWeight: actif ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (verrou) ...[
              const Icon(
                Icons.lock_rounded,
                size: 13,
                color: BureauCouleurs.navGroupe,
              ),
              const SizedBox(width: 6),
            ],
            if (badge.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D3A66),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: BureauCouleurs.navTexte,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ] else if (pointEtat) ...[
              const Icon(
                Icons.circle,
                size: 7,
                color: BureauCouleurs.navGroupe,
              ),
              const SizedBox(width: 10),
            ] else
              const SizedBox(width: 6),
          ],
        ],
      ),
    );
    return Tooltip(
      message: repliee ? libelle : '',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          hoverColor: Colors.white.withValues(alpha: 0.08),
          focusColor: Colors.white.withValues(alpha: 0.14),
          child: contenu,
        ),
      ),
    );
  }

  /// Pied d'état 28 px, détail technique permanent.
  /// Base locale, synchro, file, projection, version.
  Widget _piedEtat(AppState etat) {
    final horsLigne = _donnees.horsLigne;
    final synchro = _donnees.synchroniseLe;
    final gauche =
        'Synchro ${synchro == null ? '—' : _heureDe(synchro)} · '
        'File ${_nombre(_donnees.fileEnAttente)} · '
        'Conflits ${_nombre(_donnees.conflitsSynchro)}'
        '${_donnees.conflitsSynchro > 0 ? ' · choix humain requis' : ''}'
        '${horsLigne ? ' · Hors ligne, données locales' : ''}';
    const style = TextStyle(fontSize: 12, color: BureauCouleurs.attenue);
    return Container(
      height: 28,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: BureauCouleurs.bordure)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(
            Icons.circle,
            size: 7,
            color:
                _donnees.conflitsSynchro > 0
                    ? BureauCouleurs.rouge
                    : horsLigne
                    ? BureauCouleurs.bleuClair
                    : BureauCouleurs.vert,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              gauche,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          if (_donnees.dureeChargementMs > 0)
            Text(
              '${_donnees.dureeChargementMs} ms',
              style: const TextStyle(
                fontSize: 12,
                color: BureauCouleurs.attenue,
              ),
            ),
          if (_donnees.fileEnAttente > 0 && !horsLigne)
            TextButton(
              onPressed: _rejouer,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 24),
                foregroundColor: BureauCouleurs.bleuFonce,
              ),
              child: const Text('Envoyer', style: TextStyle(fontSize: 12)),
            ),
          const Text('Version $versionBureau', style: style),
        ],
      ),
    );
  }

  Widget _contenu(
    AppState etat,
    List<BureauModule> modules,
    double marge,
    double rail,
  ) {
    return _contenuPrincipal(etat, modules, marge, rail);
  }

  Widget _contenuPrincipal(
    AppState etat,
    List<BureauModule> modules,
    double marge,
    double rail,
  ) {
    if (_chargement && _premierChargement) {
      return const Center(child: CircularProgressIndicator());
    }
    // Réception tablette permanente logiciel, tous modules.
    // Écrans montés une fois, masqués hors module, jamais détruits
    // par navigation. Serveur local, sondage, cache, programme,
    // aperçu et fenêtre TV gardés. Heure figée captures seulement,
    // aucun montage masqué pendant goldens.
    final permanent = widget.heureFixe == null;
    bool acces(BureauModule module) => accesModuleBureau(
      etat.role,
      module,
      estTutelle: etat.church?.isMere == false,
    );
    final tablettePermanente =
        permanent && acces(BureauModule.projectionTablette);
    final regiePermanente = permanent && acces(BureauModule.projection);
    if (!tablettePermanente && !regiePermanente) {
      return _contenuModule(etat, modules, marge, rail);
    }
    final modulePermanent =
        (_module == BureauModule.projectionTablette && tablettePermanente) ||
        (_module == BureauModule.projection && regiePermanente);
    return Stack(
      children: [
        if (tablettePermanente)
          Positioned.fill(
            child: Offstage(
              offstage: _module != BureauModule.projectionTablette,
              child: TickerMode(
                enabled: _module == BureauModule.projectionTablette,
                child: _pageProjectionTablette(marge),
              ),
            ),
          ),
        if (regiePermanente)
          Positioned.fill(
            child: Offstage(
              offstage: _module != BureauModule.projection,
              child: TickerMode(
                enabled: _module == BureauModule.projection,
                child: _pageProjection(
                  marge,
                  actif: _module == BureauModule.projection,
                ),
              ),
            ),
          ),
        if (!modulePermanent)
          Positioned.fill(child: _contenuModule(etat, modules, marge, rail)),
      ],
    );
  }

  Widget _contenuModule(
    AppState etat,
    List<BureauModule> modules,
    double marge,
    double rail,
  ) {
    if (_importGeneral) return const ImportGeneralScreen(embarque: true);
    if (_module == BureauModule.tableauBord) {
      return _tableauBord(etat, modules, marge, rail);
    }
    if (!accesModuleBureau(
      etat.role,
      _module,
      estTutelle: etat.church?.isMere == false,
    )) {
      return _pageVerrouille18(etat, marge, _module);
    }
    if (_module == BureauModule.centreAccueil) {
      return _pageCentreAccueil(marge);
    }
    if (_module == BureauModule.projectionTablette) {
      return _pageProjectionTablette(marge);
    }
    if (_module == BureauModule.projection) {
      return _pageProjection(marge);
    }
    if (_module == BureauModule.melangeurDirect) {
      return _pageProjection(marge, melangeur: true);
    }
    if (_module == BureauModule.parametres) {
      return _pageParametres(etat, marge);
    }
    if (_module == BureauModule.personnel) {
      return const PersonnelPaieScreen(embarque: true);
    }
    if (_groupesComplet && _module == BureauModule.departements) {
      return _pageGroupes(etat, marge);
    }
    if (_module18) return _page18(etat, marge);
    if (_moduleLot2 && _source2 != null) return _pageLot2(etat, marge);
    if (_moduleLot3 && _source3 != null) return _pageLot3(etat, marge, rail);
    return _pageModule(etat, _module, marge);
  }

  /// En-tête de page : titre, date, périmètre, période.
  Widget _entetePage(
    AppState etat,
    String titre, {
    String? periode,
    List<Widget> actions = const [],
  }) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Text(
            titre,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: BureauCouleurs.texte,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$_dateCourte · ${_perimetre(etat)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                color: BureauCouleurs.attenue,
              ),
            ),
          ),
          if (periode != null)
            Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: BureauCouleurs.bordure),
              ),
              child: Text(
                periode,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
          ),
          IconButton(
            tooltip: 'Actualiser  Ctrl R',
            visualDensity: VisualDensity.compact,
            onPressed: _charger,
            icon: const Icon(Icons.refresh_rounded, size: 19),
          ),
        ],
      ),
    );
  }

  /// Vrai tableau de bord bureau, sans défilement de page.
  /// Colonne principale chiffres, graphique, tableau.
  /// Rail droit agenda, à traiter, projection en retrait.
  Widget _tableauBord(
    AppState etat,
    List<BureauModule> modules,
    double marge,
    double rail,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entetePage(etat, 'Tableau de bord', periode: 'Ce mois'),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _rangeeChiffres(etat, modules),
                      const SizedBox(height: 12),
                      Expanded(flex: 5, child: _panneauGraphique(etat)),
                      const SizedBox(height: 12),
                      Expanded(
                        flex: 6,
                        child: _panneauTableauPrincipal(modules),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(width: rail, child: _railDroit()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Quatre chiffres clés réels, période dite, aucun raccourci.
  /// Aucune comparaison inventée, API sans période précédente.
  Widget _rangeeChiffres(AppState etat, List<BureauModule> modules) {
    final cellules = <(IconData, String, String, String, VoidCallback?)>[
      (
        Icons.how_to_reg_rounded,
        _nombre(_donnees.presencesMois),
        'Présents ce mois',
        '',
        null,
      ),
      (
        Icons.account_balance_wallet_rounded,
        etat.canReadFinances ? formatFcfa(_donnees.recettesMois) : 'Réservé',
        'Recettes ce mois',
        '',
        null,
      ),
      (
        Icons.favorite_rounded,
        _nombre(_donnees.compteurs[BureauModule.pastoral] ?? 0),
        'Suivi pastoral',
        '',
        null,
      ),
      (
        Icons.groups_rounded,
        _nombre(_donnees.groupes.length),
        'Équipes',
        '',
        null,
      ),
    ];
    return SizedBox(
      height: 84,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cellules.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: _celluleChiffre(cellules[i])),
          ],
        ],
      ),
    );
  }

  Widget _celluleChiffre(
    (IconData, String, String, String, VoidCallback?) cellule,
  ) {
    final (icone, valeur, libelle, periode, onTap) = cellule;
    final contenu = Container(
      decoration: _decorationPanneau(),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: BureauCouleurs.bleuDoux,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icone, size: 19, color: BureauCouleurs.bleu),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    valeur,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.texte,
                      height: 1.1,
                    ),
                  ),
                ),
                Text(
                  periode.isEmpty ? libelle : '$libelle · $periode',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: BureauCouleurs.attenue,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return contenu;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: contenu,
      ),
    );
  }

  BoxDecoration _decorationPanneau() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: BureauCouleurs.bordure),
  );

  /// Panneau bureau : titre court, lien module, corps dense.
  Widget _panneau(
    String titre, {
    BureauModule? module,
    VoidCallback? onOuvrir,
    required Widget enfant,
  }) {
    return Container(
      decoration: _decorationPanneau(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 38,
            child: Row(
              children: [
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.texte,
                    ),
                  ),
                ),
                if (module != null || onOuvrir != null)
                  IconButton(
                    tooltip: 'Ouvrir $titre',
                    visualDensity: VisualDensity.compact,
                    onPressed: onOuvrir ?? () => _ouvrir(module!),
                    icon: const Icon(Icons.chevron_right_rounded, size: 19),
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Expanded(child: enfant),
        ],
      ),
    );
  }

  /// Graphique principal unique, barres réelles du mois.
  /// Recettes, dépenses, solde. Aucune série inventée.
  Widget _panneauGraphique(AppState etat) {
    if (!etat.canReadFinances) {
      return _panneau(
        'Activité · mois en cours',
        enfant: _tableauLignes(
          [
            BureauLigne(
              'Présences',
              'Ce mois',
              _nombre(_donnees.presencesMois),
            ),
            BureauLigne('Cultes', 'Ce mois', _nombre(_donnees.cultesMois)),
            BureauLigne(
              'Membres actifs',
              'Aujourd’hui',
              _nombre(_donnees.membresActifs),
            ),
          ],
          colonnes: const ['Indicateur', 'Période', 'Valeur'],
        ),
      );
    }
    final recettes = _donnees.recettesMois;
    final depenses = _donnees.depensesMois;
    final solde = _donnees.soldeMois;
    final max = [
      recettes.abs(),
      depenses.abs(),
      solde.abs(),
      1,
    ].reduce((a, b) => a > b ? a : b);
    final partDepenses =
        recettes == 0 ? 0 : (depenses.abs() * 100 / recettes.abs()).round();
    final partSolde =
        recettes == 0 ? 0 : (solde * 100 / recettes.abs()).round();
    return _panneau(
      'Comptabilité · mois en cours',
      enfant: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 5; i++)
                          const Divider(
                            height: 1,
                            color: BureauCouleurs.bordure,
                          ),
                      ],
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _barreGraphique(
                        'Recettes',
                        recettes,
                        max,
                        BureauCouleurs.bleu,
                      ),
                      _barreGraphique(
                        'Dépenses',
                        depenses,
                        max,
                        BureauCouleurs.bleuClair,
                      ),
                      _barreGraphique(
                        'Solde',
                        solde,
                        max,
                        solde >= 0 ? BureauCouleurs.vert : BureauCouleurs.rouge,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Dépenses : $partDepenses % des recettes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ),
                Text(
                  'Solde : $partSolde % des recettes',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: BureauCouleurs.texte,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _barreGraphique(String libelle, int valeur, int max, Color couleur) {
    return Expanded(
      child: LayoutBuilder(
        builder: (context, contraintes) {
          final hauteurBarre = ((contraintes.maxHeight - 52) *
                  (valeur.abs() / max))
              .clamp(4.0, contraintes.maxHeight - 52);
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                formatFcfa(valeur),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: BureauCouleurs.texte,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 68,
                height: hauteurBarre,
                decoration: BoxDecoration(
                  color: couleur,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                libelle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Tableau principal à onglets, défilement interne.
  /// À valider, prochains cultes, annexes. Action par ligne.
  /// Rail droit seul domicile des tâches À traiter du rôle.
  /// Centre sans aucun sujet déjà visible dans le rail.
  Widget _panneauTableauPrincipal(List<BureauModule> modules) {
    final avecAnnexes = modules.contains(BureauModule.annexes);
    final onglets = [
      'À valider',
      'Prochains cultes',
      if (avecAnnexes) 'Annexes',
    ];
    if (_ongletTableau == 0) {
      return _panneauCentreValidations(modules, onglets);
    }
    final (lignes, colonnes, module) = switch (_ongletTableau) {
      2 when avecAnnexes => (
        _donnees.lignes[BureauModule.annexes] ?? const <BureauLigne>[],
        const ['Annexe', 'Ville', 'Membres'],
        BureauModule.annexes,
      ),
      _ => (
        _donnees.lignes[BureauModule.cultes] ?? const <BureauLigne>[],
        const ['Culte', 'Lieu', 'Date et heure'],
        BureauModule.cultes,
      ),
    };
    return Container(
      decoration: _decorationPanneau(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _enteteOnglets(onglets),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Expanded(
            child: _tableauLignes(
              lignes,
              colonnes: colonnes,
              onLigne: (_) => _ouvrir(module),
            ),
          ),
        ],
      ),
    );
  }

  Widget _enteteOnglets(List<String> onglets) {
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          const SizedBox(width: 8),
          for (var i = 0; i < onglets.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton(
                onPressed: () => setState(() => _ongletTableau = i),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor:
                      _ongletTableau == i
                          ? BureauCouleurs.bleuDoux
                          : Colors.transparent,
                  foregroundColor:
                      _ongletTableau == i
                          ? BureauCouleurs.bleuFonce
                          : BureauCouleurs.attenue,
                ),
                child: Text(
                  onglets[i],
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Centre À valider, données réelles déjà chargées seulement.
  /// Validations explicites des modules du rôle, puis activité
  /// récente visiteurs, documents, annonces, événements.
  /// Tout sujet du rail droit est exclu, agenda compris.
  /// Aucune tâche inventée, aucune série inventée.
  Widget _panneauCentreValidations(
    List<BureauModule> modules,
    List<String> onglets,
  ) {
    String cle(String titre) => titre.trim().toLowerCase();
    final vus = <String>{
      for (final n in _donnees.notifications) cle(n.titre),
      for (final c in (_donnees.lignes[BureauModule.cultes] ??
              const <BureauLigne>[])
          .take(2))
        cle(c.titre),
      for (final e in (_donnees.lignes[BureauModule.evenements] ??
              const <BureauLigne>[])
          .take(3))
        cle(e.titre),
    };
    bool enAttente(BureauLigne ligne) {
      final texte = '${ligne.detail} ${ligne.valeur}'.toLowerCase();
      return texte.contains('valider') ||
          texte.contains('en attente') ||
          texte.contains('en_attente') ||
          texte.contains('à classer');
    }

    final validations = <(BureauLigne, BureauModule)>[];
    const modulesValidation = [
      BureauModule.visiteurs,
      BureauModule.documents,
      BureauModule.communication,
      BureauModule.annexes,
      BureauModule.membres,
      BureauModule.evenements,
      BureauModule.departements,
      BureauModule.patrimoine,
    ];
    for (final module in modulesValidation) {
      if (!modules.contains(module)) continue;
      for (final ligne in _donnees.lignes[module] ?? const <BureauLigne>[]) {
        if (enAttente(ligne) && vus.add(cle(ligne.titre))) {
          validations.add((ligne, module));
        }
      }
    }
    final activite = <(BureauLigne, BureauModule)>[];
    const modulesActivite = [
      BureauModule.visiteurs,
      BureauModule.documents,
      BureauModule.communication,
      BureauModule.evenements,
    ];
    for (final module in modulesActivite) {
      if (!modules.contains(module)) continue;
      for (final ligne in _donnees.lignes[module] ?? const <BureauLigne>[]) {
        if (vus.add(cle(ligne.titre))) activite.add((ligne, module));
      }
    }
    final entrees = [...validations, ...activite].take(10).toList();
    final moduleParTitre = {for (final e in entrees) cle(e.$1.titre): e.$2};
    return Container(
      decoration: _decorationPanneau(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _enteteOnglets(onglets),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          if (validations.isEmpty)
            Container(
              height: 36,
              color: BureauCouleurs.fondDoux,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: BureauCouleurs.vert,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activite.isEmpty
                          ? 'Aucune validation distincte en attente.'
                          : 'Aucune validation distincte en attente. '
                              'Activité récente réelle ci-dessous.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _charger,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Actualiser'),
                  ),
                ],
              ),
            ),
          Expanded(
            child:
                entrees.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Aucune activité récente chargée.',
                        style: TextStyle(
                          color: BureauCouleurs.attenue,
                          fontSize: 13,
                        ),
                      ),
                    )
                    : _tableauLignes(
                      [for (final e in entrees) e.$1],
                      colonnes: const ['Sujet', 'Détail', 'État'],
                      titresAlerte: {for (final e in validations) e.$1.titre},
                      onLigne: (ligne) {
                        final module = moduleParTitre[cle(ligne.titre)];
                        if (module != null) _ouvrir(module);
                      },
                    ),
          ),
        ],
      ),
    );
  }

  /// Rail droit, à traiter seulement. Aucune carte raccourci doublon.
  Widget _railDroit() {
    return _panneau(
      'À traiter',
      onOuvrir: _notifications,
      enfant: _listeCompacte(
        _donnees.notifications,
        vide: 'Rien à traiter.',
        alerte: true,
        onTap: _notifications,
      ),
    );
  }

  Widget _listeCompacte(
    List<BureauLigne> lignes, {
    required String vide,
    bool alerte = false,
    required VoidCallback onTap,
  }) {
    if (lignes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          vide,
          style: const TextStyle(color: BureauCouleurs.attenue, fontSize: 13),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: lignes.length,
      itemBuilder: (_, i) {
        final l = lignes[i];
        return InkWell(
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                if (alerte) ...[
                  const Icon(
                    Icons.circle,
                    size: 8,
                    color: BureauCouleurs.rouge,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.titre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: BureauCouleurs.texte,
                          height: 1.15,
                        ),
                      ),
                      if (l.detail.isNotEmpty)
                        Text(
                          l.detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: BureauCouleurs.attenue,
                            height: 1.15,
                          ),
                        ),
                    ],
                  ),
                ),
                if (l.valeur.isNotEmpty)
                  Text(
                    l.valeur,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Tableau bureau : en-tête fixe, lignes 36 px zébrées,
  /// valeurs à droite, défilement interne, action par ligne.
  Widget _tableauLignes(
    List<BureauLigne> lignes, {
    required List<String> colonnes,
    bool alerte = false,
    Set<String> titresAlerte = const {},
    void Function(BureauLigne)? onLigne,
  }) {
    if (lignes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Text(
          'Rien.',
          style: TextStyle(color: BureauCouleurs.attenue, fontSize: 13),
        ),
      );
    }
    final sansDetail = lignes.every((l) => l.detail.isEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 28,
          color: BureauCouleurs.fondDoux,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(
                flex: sansDetail ? 6 : 5,
                child: _titreColonne(colonnes[0]),
              ),
              if (!sansDetail)
                Expanded(flex: 3, child: _titreColonne(colonnes[1])),
              Expanded(
                flex: 3,
                child: _titreColonne(colonnes[2], droite: true),
              ),
              if (onLigne != null) const SizedBox(width: 34),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: lignes.length,
            itemBuilder:
                (_, i) => _rangeeTableau(
                  lignes[i],
                  i,
                  alerte || titresAlerte.contains(lignes[i].titre),
                  onLigne,
                  sansDetail: sansDetail,
                ),
          ),
        ),
      ],
    );
  }

  Widget _titreColonne(String texte, {bool droite = false}) {
    return Text(
      texte.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: droite ? TextAlign.right : TextAlign.left,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: BureauCouleurs.attenue,
      ),
    );
  }

  Widget _rangeeTableau(
    BureauLigne l,
    int index,
    bool alerte,
    void Function(BureauLigne)? onLigne, {
    bool sansDetail = false,
  }) {
    final rangee = Container(
      height: 36,
      color: index.isOdd ? BureauCouleurs.fondDoux : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          if (alerte) ...[
            const Icon(Icons.circle, size: 8, color: BureauCouleurs.rouge),
            const SizedBox(width: 8),
          ],
          Expanded(
            flex: sansDetail ? 6 : 5,
            child: Text(
              l.titre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: BureauCouleurs.texte,
              ),
            ),
          ),
          if (!sansDetail)
            Expanded(
              flex: 3,
              child: Text(
                l.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ),
          Expanded(
            flex: 3,
            child: Text(
              l.valeur,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: BureauCouleurs.texte,
              ),
            ),
          ),
          if (onLigne != null)
            const SizedBox(
              width: 34,
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: BureauCouleurs.attenue,
              ),
            ),
        ],
      ),
    );
    if (onLigne == null) return rangee;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: () => onLigne(l), child: rangee),
    );
  }

  String _lotModule(BureauModule module) => switch (module) {
    BureauModule.membres ||
    BureauModule.cultes ||
    BureauModule.visiteurs ||
    BureauModule.departements => 'Gestion',
    BureauModule.comptabilite || BureauModule.rapports => 'Gestion',
    _ => 'Gestion',
  };

  /// Page module bureau : barre d'outils, tableau plein cadre,
  /// filtre local réel, lot de gestion annoncé honnêtement.
  Widget _pageModule(AppState etat, BureauModule module, double marge) {
    final toutes = _donnees.lignes[module] ?? const <BureauLigne>[];
    final filtre = normaliserRecherche(_filtreModule);
    final lignes =
        filtre.isEmpty
            ? toutes
            : toutes
                .where(
                  (l) => normaliserRecherche(
                    '${l.titre} ${l.detail} ${l.valeur}',
                  ).contains(filtre),
                )
                .toList();
    final compteur = _donnees.compteurs[module];
    final colonnes = switch (module) {
      BureauModule.membres => const ['Membre', 'Département', 'Matricule'],
      BureauModule.cultes => const ['Culte', 'Lieu', 'Date et heure'],
      BureauModule.visiteurs => const ['Visiteur', 'Habitation', 'Venue'],
      BureauModule.departements => const ['Nom', 'Type', ''],
      BureauModule.evenements => const ['Événement', 'Lieu', 'Date'],
      BureauModule.comptabilite => const ['Écriture', '', 'Montant'],
      BureauModule.communication => const ['Annonce', 'Texte', ''],
      BureauModule.documents => const ['Document', 'Catégorie', 'Référence'],
      BureauModule.patrimoine => const ['Bien', 'Catégorie', 'Inventaire'],
      BureauModule.rapports => const ['Indicateur', '', 'Valeur'],
      BureauModule.annexes => const ['Annexe', 'Ville', 'Membres'],
      _ => const ['Titre', 'Détail', 'Valeur'],
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entetePage(
            etat,
            module.libelle,
            periode: _lotModule(module),
            actions: [
              if (const {
                BureauModule.communication,
                BureauModule.documents,
                BureauModule.patrimoine,
              }.contains(module))
                FilledButton.icon(
                  onPressed: () => _formulaireModuleAction(module),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouveau'),
                ),
              if (module == BureauModule.annexes && etat.isAdmin)
                FilledButton.icon(
                  onPressed: _formulaireAnnexeBureau,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouvelle annexe'),
                ),
              if (compteur != null)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Text(
                    _nombre(compteur),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.texte,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (module == BureauModule.comptabilite) ...[
            SizedBox(height: 300, child: _panneauGraphique(etat)),
            const SizedBox(height: 12),
          ],
          Expanded(
            child: Container(
              decoration: _decorationPanneau(),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 46,
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 300,
                          height: 32,
                          child: TextField(
                            onChanged: (v) => setState(() => _filtreModule = v),
                            style: const TextStyle(fontSize: 13),
                            decoration: const InputDecoration(
                              hintText: 'Filtrer la liste…',
                              prefixIcon: Icon(Icons.search_rounded, size: 17),
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${_nombre(lignes.length)} ligne'
                          '${lignes.length > 1 ? 's' : ''}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: BureauCouleurs.attenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: BureauCouleurs.bordure),
                  Expanded(
                    child:
                        lignes.isEmpty
                            ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: Text(
                                'Aucune donnée.',
                                style: TextStyle(
                                  color: BureauCouleurs.attenue,
                                  fontSize: 13,
                                ),
                              ),
                            )
                            : _tableauLignes(
                              lignes,
                              colonnes: colonnes,
                              onLigne: _detailLigne,
                            ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Création réelle modules événements, communication,
  /// documents, patrimoine. Autosave, API existante, recharge.
  Future<void> _formulaireModuleAction(BureauModule module) async {
    final etat = context.read<AppState>();
    final config = switch (module) {
      BureauModule.evenements => (
        'Nouvel événement',
        ['Titre', 'Lieu', 'Date et heure ISO'],
      ),
      BureauModule.communication => (
        'Nouvelle annonce',
        ['Titre', 'Message', 'Diffusion'],
      ),
      BureauModule.documents => (
        'Nouveau document',
        ['Titre', 'Catégorie', 'Référence automatique'],
      ),
      BureauModule.patrimoine => (
        'Nouveau bien',
        ['Nom', 'Catégorie', 'Code inventaire automatique'],
      ),
      _ => ('Nouveau', ['Titre', 'Détail', 'Valeur']),
    };
    final champs = [for (var i = 0; i < 3; i++) TextEditingController()];
    final autosave = BureauAutosave('module_${module.name}', {
      for (var i = 0; i < 3; i++) 'champ$i': champs[i],
    });
    await autosave.demarrer();
    if (!mounted) return;
    final categories =
        module == BureauModule.documents
            ? bureauCategoriesDocument
            : module == BureauModule.patrimoine
            ? bureauCategoriesPatrimoine
            : const <String, String>{};
    if (categories.isNotEmpty &&
        !categories.containsKey(champs[1].text.trim())) {
      final brut = champs[1].text.trim().toLowerCase();
      champs[1].text =
          categories.entries
              .where((e) => e.value.toLowerCase() == brut)
              .map((e) => e.key)
              .firstOrNull ??
          'autre';
    }
    if (module == BureauModule.communication &&
        !const {'oui', 'non'}.contains(champs[2].text.trim().toLowerCase())) {
      champs[2].text = 'oui';
    }
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(config.$1),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child:
                          i == 1 && categories.isNotEmpty
                              ? StatefulBuilder(
                                builder:
                                    (
                                      context,
                                      maj,
                                    ) => DropdownButtonFormField<String>(
                                      initialValue: champs[1].text,
                                      decoration: InputDecoration(
                                        labelText: config.$2[i],
                                        border: const OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                      items: [
                                        for (final e in categories.entries)
                                          DropdownMenuItem(
                                            value: e.key,
                                            child: Text(e.value),
                                          ),
                                      ],
                                      onChanged:
                                          (v) => maj(
                                            () => champs[1].text = v ?? 'autre',
                                          ),
                                    ),
                              )
                              : i == 2 && module == BureauModule.communication
                              ? StatefulBuilder(
                                builder:
                                    (context, maj) =>
                                        DropdownButtonFormField<String>(
                                          initialValue: champs[2].text,
                                          decoration: InputDecoration(
                                            labelText: config.$2[i],
                                            border: const OutlineInputBorder(),
                                            isDense: true,
                                          ),
                                          items: const [
                                            DropdownMenuItem(
                                              value: 'oui',
                                              child: Text('Oui'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'non',
                                              child: Text('Non'),
                                            ),
                                          ],
                                          onChanged:
                                              (v) => maj(
                                                () =>
                                                    champs[2].text = v ?? 'oui',
                                              ),
                                        ),
                              )
                              : i == 2 &&
                                  const {
                                    BureauModule.documents,
                                    BureauModule.patrimoine,
                                  }.contains(module)
                              ? ListTile(
                                dense: true,
                                leading: const Icon(Icons.lock_outline_rounded),
                                title: Text(config.$2[i]),
                                subtitle: const Text(
                                  'Généré à l’enregistrement, non modifiable',
                                ),
                              )
                              : TextField(
                                controller: champs[i],
                                decoration: InputDecoration(
                                  labelText:
                                      i == 0
                                          ? '${config.$2[i]} *'
                                          : config.$2[i],
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                    ),
                  ValueListenableBuilder<String>(
                    valueListenable: BureauAutosave.etat,
                    builder:
                        (context, valeur, _) => Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            valeur,
                            style: const TextStyle(
                              fontSize: 12,
                              color: BureauCouleurs.attenue,
                            ),
                          ),
                        ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Enregistrer'),
              ),
            ],
          ),
    );
    if (ok != true || champs[0].text.trim().isEmpty) return;
    try {
      final api = etat.api;
      switch (module) {
        case BureauModule.evenements:
          await api.createActivite(
            titre: champs[0].text.trim(),
            lieu: champs[1].text.trim(),
            dateHeure:
                champs[2].text.trim().isEmpty
                    ? DateTime.now().toIso8601String()
                    : champs[2].text.trim(),
            statut: 'publie',
          );
        case BureauModule.communication:
          await api.createAnnonce(
            title: champs[0].text.trim(),
            body: champs[1].text.trim(),
            broadcast: champs[2].text.trim().toLowerCase() != 'non',
          );
        case BureauModule.documents:
          await api.createDocument(
            titre: champs[0].text.trim(),
            categorie: champs[1].text.trim(),
          );
        case BureauModule.patrimoine:
          await api.createBienPatrimoine(
            nom: champs[0].text.trim(),
            categorie: champs[1].text.trim(),
          );
        default:
          return;
      }
      await autosave.effacer();
      await _charger();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Enregistré')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Échec, brouillon gardé. $e')));
      }
    }
  }

  /// Création annexe bureau, API POST /eglises existante.
  /// Admin seulement, aligné serveur. Mère et tutelle même
  /// formulaire, accès seul différent. Autosave brouillon local,
  /// codes tutelle et fidèle affichés, liste rafraîchie.
  Future<void> _formulaireAnnexeBureau() async {
    final etat = context.read<AppState>();
    if (!etat.isAdmin) return;
    final nom = TextEditingController();
    final ville = TextEditingController();
    final telephone = TextEditingController();
    final email = TextEditingController();
    final autosave = BureauAutosave('annexe_creation', {
      'nom': nom,
      'ville': ville,
      'telephone': telephone,
      'email': email,
    });
    await autosave.demarrer();
    if (!mounted) return;
    String? erreur;
    bool valide() {
      final tel = telephone.text.trim();
      final mel = email.text.trim();
      return nom.text.trim().length >= 2 &&
          ville.text.trim().length >= 2 &&
          (tel.isEmpty || tel.length >= 8) &&
          (mel.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mel));
    }

    Widget champ(
      TextEditingController controleur,
      String libelle, {
      TextInputType? clavier,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controleur,
          keyboardType: clavier,
          decoration: InputDecoration(
            labelText: libelle,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );
    }

    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => StatefulBuilder(
            builder:
                (dialog, maj) => AlertDialog(
                  title: const Text('Nouvelle annexe'),
                  content: SizedBox(
                    width: 480,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          champ(nom, 'Nom de l’annexe *'),
                          champ(ville, 'Ville *'),
                          champ(
                            telephone,
                            'Téléphone, facultatif',
                            clavier: TextInputType.phone,
                          ),
                          champ(
                            email,
                            'E-mail, facultatif',
                            clavier: TextInputType.emailAddress,
                          ),
                          const Text(
                            'Codes générés automatiquement à la création.',
                            style: TextStyle(
                              fontSize: 13,
                              color: BureauCouleurs.attenue,
                            ),
                          ),
                          if (erreur != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              erreur!,
                              style: const TextStyle(
                                fontSize: 13,
                                color: BureauCouleurs.rouge,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          ValueListenableBuilder<String>(
                            valueListenable: BureauAutosave.etat,
                            builder:
                                (context, valeur, _) => Text(
                                  valeur,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: BureauCouleurs.attenue,
                                  ),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () {
                        if (!valide()) {
                          maj(
                            () =>
                                erreur =
                                    'Nom et ville requis, deux lettres minimum. '
                                    'Téléphone huit caractères minimum si renseigné. '
                                    'E-mail valide si renseigné.',
                          );
                          return;
                        }
                        Navigator.pop(dialog, true);
                      },
                      child: const Text('Créer l’annexe'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) {
      autosave.disposer();
      return;
    }
    try {
      final annexe = await etat.api.createSubChurch(
        name: nom.text.trim(),
        city: ville.text.trim(),
        phone: telephone.text.trim().isEmpty ? null : telephone.text.trim(),
        email: email.text.trim().isEmpty ? null : email.text.trim(),
      );
      await autosave.effacer();
      autosave.disposer();
      await _charger();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Annexe créée.')));
      await showDialog<void>(
        context: context,
        builder:
            (dialog) => AlertDialog(
              title: const Text('Annexe créée'),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      annexe.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ligneCodeAnnexe(dialog, 'Code tutelle', annexe.code),
                    if ((annexe.codeFidele ?? '').isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _ligneCodeAnnexe(
                        dialog,
                        'Code fidèle',
                        annexe.codeFidele!,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Fermer'),
                ),
              ],
            ),
      );
    } catch (e) {
      autosave.disposer();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Échec, brouillon gardé. $e')));
      }
    }
  }

  Widget _ligneCodeAnnexe(BuildContext dialog, String libelle, String code) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                libelle,
                style: const TextStyle(
                  fontSize: 12,
                  color: BureauCouleurs.attenue,
                ),
              ),
              Text(
                code,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (dialog.mounted) {
              ScaffoldMessenger.of(
                dialog,
              ).showSnackBar(const SnackBar(content: Text('Code copié.')));
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copier'),
        ),
      ],
    );
  }

  Future<void> _detailLigne(BureauLigne l) async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l.titre),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (l.detail.isNotEmpty) Text(l.detail),
                  if (l.valeur.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      l.valeur,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  /// Paramètres bureau : compte, église, synchro, sortie.
  /// Données réelles seulement, aucune porte morte.
  Widget _pageParametres(AppState etat, double marge) {
    final source5 = widget.source;
    if (source5 is BureauSourceLot5) {
      return Padding(
        padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
        child: _PageSynchroLot5(
          source: source5 as BureauSourceLot5,
          donnees: _donnees,
          entete: _entetePage(
            etat,
            'Paramètres',
            periode: 'Synchronisation',
            actions: [
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: OutlinedButton.icon(
                  onPressed: _ouvrirImportGeneral,
                  icon: const Icon(Icons.upload_file_outlined, size: 16),
                  label: const Text('Import général'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: FilledButton.icon(
                  onPressed: _donnees.horsLigne ? null : _rejouer,
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  style: FilledButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleu,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  label: const Text('Synchroniser'),
                ),
              ),
              _boutonLangue(),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: OutlinedButton.icon(
                  onPressed: _verifierMiseAJour,
                  icon: const Icon(Icons.system_update_rounded, size: 16),
                  label: const Text('Mise à jour'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: OutlinedButton.icon(
                  onPressed: () => etat.logout(),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text('Se déconnecter'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
            ],
          ),
          panneau: _panneau,
          recharger: _charger,
        ),
      );
    }
    final lignes = [
      BureauLigne('Compte', etat.user?.email ?? '', etat.user?.fullName ?? ''),
      BureauLigne('Rôle', '', etat.roleLabel),
      BureauLigne(
        'Église',
        etat.church?.isMere == true ? 'Église mère' : 'Annexe sous tutelle',
        etat.church?.nomAffiche ?? '',
      ),
      BureauLigne('Annexes visibles', '', _nombre(_donnees.annexes.length)),
      BureauLigne(
        'Synchronisation',
        _donnees.horsLigne ? 'Hors ligne' : 'En ligne',
        _donnees.synchroniseLe == null ? '' : _heureDe(_donnees.synchroniseLe!),
      ),
      BureauLigne('File en attente', '', _nombre(_donnees.fileEnAttente)),
      const BureauLigne('Version', '', versionBureau),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entetePage(
            etat,
            'Paramètres',
            actions: [
              _boutonLangue(),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: OutlinedButton.icon(
                  onPressed: _verifierMiseAJour,
                  icon: const Icon(Icons.system_update_rounded, size: 16),
                  label: const Text('Mise à jour'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: OutlinedButton.icon(
                  onPressed: () => etat.logout(),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text('Se déconnecter'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    side: const BorderSide(color: BureauCouleurs.bordure),
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _panneau(
              'Compte et logiciel',
              enfant: _tableauLignes(
                lignes,
                colonnes: const ['Réglage', 'Détail', 'Valeur'],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Régie projection bureau, module secondaire lot 4.
  Widget _pageCentreAccueil(double marge) {
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: CentreAccueilScreen(
        bureau: true,
        onEnvoyerRegie: (demande) {
          setState(() {
            _nomCentreAccueil = demande.nom;
            _afficherNomCentreAccueil = demande.afficherNomTv;
            _momentCentreAccueil =
                demande.type == 'nouvelle_personne'
                    ? 'Bienvenue'
                    : 'Témoignage';
            _module = BureauModule.projection;
          });
        },
      ),
    );
  }

  Widget _pageProjectionTablette(double marge) {
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: ProjectionTabletteScreen(
        bureau: true,
        onAttenteChange: (attente) {
          if (mounted && attente != _attenteTablette) {
            setState(() => _attenteTablette = attente);
          }
        },
        onMediaAutomatique: (media) {
          if (!mounted) return;
          setState(() => _mediaTablette = media);
        },
        onProjeter: (media) {
          setState(() {
            _mediaTablette = media;
            _module = BureauModule.projection;
          });
        },
        onEcranNoir: () {
          setState(() {
            // Instance neuve, affichage automatique même écran noir répété.
            _mediaTablette = MediaProjectionTablette(
              titre: 'Écran noir',
              type: 'noir',
              statut: 'projetee',
              direct: true,
              sequence: DateTime.now().microsecondsSinceEpoch,
            );
            _module = BureauModule.projection;
          });
        },
      ),
    );
  }

  Widget _pageProjection(
    double marge, {
    bool melangeur = false,
    bool actif = true,
  }) {
    final etat = context.read<AppState>();
    final eglise = etat.church;
    // Petit écran, en-tête retiré, espace principal prioritaire.
    // Tout tient sans descendre, portes gardées compactes.
    final petit = MediaQuery.sizeOf(context).height < 600;
    // Projection maquette validée, espace travail maximal.
    // Navigation espaces compacte une ligne, aucune entête lourde.
    final compactProjection = !melangeur;
    return Padding(
      padding:
          compactProjection
              ? const EdgeInsets.all(5)
              : EdgeInsets.fromLTRB(
                marge,
                petit ? 6 : 12,
                marge,
                petit ? 6 : 14,
              ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!petit && melangeur) ...[
            _entetePage(etat, 'Régie direct', periode: 'Direct en ligne'),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: compactProjection ? 6 : 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          () =>
                              setState(() => _module = BureauModule.projection),
                      style:
                          compactProjection
                              ? FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(0, 32),
                              )
                              : null,
                      icon: const Icon(Icons.monitor_rounded, size: 16),
                      label: const Text('Culte'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          () => setState(
                            () => _module = BureauModule.melangeurDirect,
                          ),
                      style:
                          compactProjection
                              ? OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(0, 32),
                              )
                              : null,
                      icon: const Icon(Icons.live_tv_rounded, size: 16),
                      label: const Text('Régie direct'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          () => setState(
                            () => _module = BureauModule.centreAccueil,
                          ),
                      style:
                          compactProjection
                              ? OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(0, 32),
                              )
                              : null,
                      icon: const Icon(
                        Icons.volunteer_activism_rounded,
                        size: 16,
                      ),
                      label: const Text('Accueil'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          () => setState(
                            () => _module = BureauModule.projectionTablette,
                          ),
                      style:
                          compactProjection
                              ? OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(0, 32),
                              )
                              : null,
                      icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                      label: const Text('Télécommande QR'),
                    ),
                  ],
                ),
              ),
              if (compactProjection)
                Text(
                  '$_dateCourte · ${_perimetre(etat)}',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    color: BureauCouleurs.attenue,
                  ),
                ),
            ],
          ),
          SizedBox(height: compactProjection ? 5 : (petit ? 6 : 10)),
          Expanded(
            child: BureauRegieProjection(
              actif: actif,
              mode:
                  melangeur
                      ? BureauModeRegie.melangeur
                      : BureauModeRegie.projection,
              onOuvrirTablette:
                  () =>
                      setState(() => _module = BureauModule.projectionTablette),
              eglise: eglise?.nomAffiche ?? 'e-System Church',
              cleCache: 'bureau_projection_${eglise?.id ?? 'sans-eglise'}',
              heureFixe: widget.heureFixe,
              importerChants: etat.api.importerChantsProjection,
              importerBible: etat.api.importerBibleProjection,
              chargerChants: etat.api.getChantsProjection,
              nomInitial: _nomCentreAccueil,
              afficherNomInitial: _afficherNomCentreAccueil,
              momentInitial: _momentCentreAccueil,
              mediaTablette: melangeur ? null : _mediaTablette,
              nomsMembres: [
                for (final nom
                    in _donnees.membresLot2
                        .map((membre) => membre.nom.trim())
                        .where((nom) => nom.isNotEmpty)
                        .toSet())
                  nom,
              ]..sort(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _verifierMiseAJour() async {
    try {
      final manifeste = await ServiceMiseAJour().verifier();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder:
            (dialogue) => AlertDialog(
              title: const Text('Mise à jour'),
              content: Text(
                manifeste == null
                    ? 'Version $versionBureau à jour.'
                    : 'Version ${manifeste.version} signée disponible.\n${manifeste.notes}',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogue),
                  child: const Text('Fermer'),
                ),
                if (manifeste != null)
                  FilledButton(
                    onPressed: () async {
                      final navigateur = Navigator.of(dialogue);
                      final messager = ScaffoldMessenger.of(context);
                      final fichier = await ServiceMiseAJour().telecharger(
                        manifeste,
                      );
                      navigateur.pop();
                      if (mounted) {
                        messager.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Installateur vérifié, ${fichier.path}',
                            ),
                          ),
                        );
                      }
                    },
                    child: const Text('Télécharger'),
                  ),
              ],
            ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mise à jour non vérifiée, refusée.')),
      );
    }
  }

  Future<void> _rejouer() async {
    final envoyees = await widget.source.rejouerFile(context.read<AppState>());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$envoyees envoyée(s) · conflits gardés en file')),
    );
    await _charger();
  }

  Future<void> _aide() async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Aide et raccourcis'),
            content: const SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ctrl K · recherche globale'),
                  SizedBox(height: 8),
                  Text('Ctrl R · actualiser'),
                  SizedBox(height: 8),
                  Text('Échap · fermer'),
                  SizedBox(height: 8),
                  Text('Nouveau · actions par rôle, lot annoncé'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  Future<void> _notifications() async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('À traiter'),
            content: SizedBox(
              width: 520,
              child:
                  _donnees.notifications.isEmpty
                      ? const Text('Rien à traiter.')
                      : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final n in _donnees.notifications)
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.circle,
                                size: 8,
                                color: BureauCouleurs.rouge,
                              ),
                              title: Text(n.titre),
                              subtitle:
                                  n.detail.isEmpty ? null : Text(n.detail),
                              trailing:
                                  n.valeur.isEmpty ? null : Text(n.valeur),
                            ),
                        ],
                      ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }
}

class _RechercheGlobale extends StatefulWidget {
  const _RechercheGlobale({required this.source});
  final BureauSource source;

  @override
  State<_RechercheGlobale> createState() => _RechercheGlobaleState();
}

class _RechercheGlobaleState extends State<_RechercheGlobale> {
  Timer? _delai;
  final _saisie = TextEditingController();
  List<BureauResultat> _resultats = const [];
  String _referenceBible = '';
  bool _enCours = false;

  @override
  void dispose() {
    _delai?.cancel();
    _saisie.dispose();
    super.dispose();
  }

  void _chercher(String requete) {
    _delai?.cancel();
    _delai = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _enCours = true);
      final resultats = await widget.source.rechercher(
        context.read<AppState>(),
        requete,
      );
      if (!mounted) return;
      setState(() {
        _resultats = resultats;
        _enCours = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape):
            () => Navigator.pop(context),
      },
      child: AlertDialog(
        title: const Text('Recherche globale'),
        content: SizedBox(
          width: 620,
          height: 440,
          child: Column(
            children: [
              BureauChampReferenceBible(
                controller: _saisie,
                autofocus: true,
                hintText: 'Membre, culte, annexe, 1 Jean 3:1-5…',
                prefixIcon: const Icon(Icons.search_rounded),
                onChanged: (v) {
                  if (_referenceBible.isNotEmpty &&
                      v.trim() != _referenceBible.trim()) {
                    setState(() => _referenceBible = '');
                  }
                  _chercher(v);
                },
                onReferenceComplete: (v) => setState(() => _referenceBible = v),
              ),
              const SizedBox(height: 14),
              Expanded(
                child:
                    _enCours
                        ? const Center(child: CircularProgressIndicator())
                        : _resultats.isEmpty && _referenceBible.isEmpty
                        ? const Center(child: Text('Tapez pour chercher'))
                        : ListView(
                          children: [
                            if (_referenceBible.isNotEmpty)
                              ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.menu_book_rounded,
                                  color: BureauCouleurs.bleu,
                                ),
                                title: Text(_referenceBible.trim()),
                                subtitle: const Text('Bible · Projection'),
                                onTap:
                                    () => Navigator.pop(
                                      context,
                                      BureauModule.projection,
                                    ),
                              ),
                            for (final r in _resultats)
                              ListTile(
                                dense: true,
                                leading: Icon(
                                  r.module.icone,
                                  color: BureauCouleurs.bleu,
                                ),
                                title: Text(r.titre),
                                subtitle: Text(r.detail),
                                onTap: () => Navigator.pop(context, r.module),
                              ),
                          ],
                        ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}
