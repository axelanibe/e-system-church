import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/organisation_config.dart';
import '../utils/organes_eglise.dart';
import '../utils/villes_pays.dart';
import 'login_plateforme_screen.dart';
import 'pare_feu_screen.dart';
import '../widgets/common_widgets.dart';
import '../widgets/confirmation_tutelle.dart';
import '../widgets/recherche_eglise.dart';
import '../widgets/selecteur_indicatif_pays.dart';

/// Validation du téléphone facultatif : vide accepté, sinon au moins
/// 8 caractères. L’indicatif choisi est préfixé à l’envoi, le serveur
/// normalise ensuite le numéro.
String? validerTelephoneFacultatif(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  if (v.trim().length < 8) return 'Téléphone invalide (8 caractères minimum).';
  return null;
}

/// Normalise un code saisi ou scanné : espaces et points retirés,
/// tirets rétablis. ESCF7K2P, esc-f-7k2p et ESC F 7K2P donnent
/// ESC-F-7K2P. Un texte hors format revient en majuscules, sans
/// espaces, pour que l’erreur simple s’applique.
String normaliserCodeEntree(String brut) {
  final compact = brut.trim().toUpperCase().replaceAll(RegExp(r'[\s.]'), '');
  final m = RegExp(r'^ESC-?([FT])?-?([A-Z0-9]{4,})$').firstMatch(compact);
  if (m == null) return compact;
  final type = m.group(1);
  return 'ESC-${type == null ? '' : '$type-'}${m.group(2)}';
}

/// Créer une organisation, maquette exacte. Sans code, organisation autonome en
/// essai 30 jours. Avec un code ESC-T, même formulaire en mode
/// Nouvelle annexe, ou champ tutelle facultatif en bas du formulaire
/// complet. La demande de tutelle part seulement après création et
/// confirmation de l’identité de la mère, en attente d’acceptation,
/// jamais automatique. Bienvenue après création, codes propres
/// affichés, ouvrir en un toucher.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.codeTutelleInitial});

  /// Code ESC-T transmis depuis Rejoindre avec un code.
  final String? codeTutelleInitial;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _churchNameController = TextEditingController();
  final _paysNomController = TextEditingController(text: 'Côte d’Ivoire');
  final _reduitController = TextEditingController();
  final _abreviationController = TextEditingController();
  final _cityController = TextEditingController();
  final _ministereController = TextEditingController();
  final _parentCodeController = TextEditingController();
  final _adminNameController = TextEditingController();
  final _adminEmailController = TextEditingController();
  final _adminPhoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _deviseController = TextEditingController(text: 'FCFA');
  final _adresseController = TextEditingController();
  String _affiliation = 'inconnu';
  String _typeOrganisation = 'eglise';

  OrganisationConfig get _organisation => organisationConfig(_typeOrganisation);

  bool _loading = false;
  bool _age13Plus = false;
  String? _error;
  bool _prefereTempleReduit = false;
  late final ControleurPaysConnexion _paysTelephone;
  bool _reduitAutomatique = true;
  bool _panneauPays = false;
  String _requetePays = '';
  bool _panneauVille = false;

  // Pays de l’église et indicatif du téléphone. Détection IP,
  // locale puis dernier réussi pour les deux sélecteurs. Le pays
  // choisi ici propose l’indicatif, un choix manuel de
  // l’indicatif reste prioritaire et mémorisé.
  String _paysIso = detecterPaysConnexion();
  bool _paysEgliseChoisi = false;

  Uint8List? _logoBytes;
  String? _logoName;

  // Bienvenue, après création réussie.
  bool _bienvenue = false;
  String _bienvenueNom = '';
  String _bienvenueCode = '';
  String? _bienvenueCodeFidele;
  String? _bienvenueTutelle;

  bool get _annexeInitiale =>
      (widget.codeTutelleInitial?.trim().isNotEmpty ?? false);

  /// Code tutelle saisi, annexe, nom ministère non rempli.
  bool get _avecTutelle {
    final code = normaliserCodeEntree(_parentCodeController.text);
    return code.isNotEmpty && typeCodeEntree(code) == TypeCodeEntree.annexe;
  }

  String? _mereId;
  String? _mereNom;

  bool get _annexe => _annexeInitiale || _avecTutelle || _mereId != null;

  @override
  void initState() {
    super.initState();
    final code = widget.codeTutelleInitial;
    if (code != null && code.trim().isNotEmpty) {
      _parentCodeController.text = normaliserCodeEntree(code);
      _affiliation = 'annexe';
    }
    _paysTelephone = ControleurPaysConnexion(
      baseUrl: baseUrlPaysDepuisContexte(context),
    );
    _paysTelephone.addListener(_suivrePaysDetecte);
    _paysTelephone.charger();
    _paysNomController.text = indicatifParIso(_paysIso).nom;
    _deviseController.text = deviseParPays[_paysIso] ?? 'FCFA';
    _parentCodeController.addListener(_rafraichirApercu);
    _cityController.addListener(_suivreVille);
    for (final c in [
      _churchNameController,
      _reduitController,
      _abreviationController,
      _ministereController,
      _cityController,
    ]) {
      c.addListener(_rafraichirApercu);
    }
  }

  void _rafraichirApercu() {
    if (mounted) setState(() {});
  }

  /// Pays détecté reçu, sélecteur Pays synchronisé tant que
  /// l'utilisateur n'a pas choisi le pays de l'église. Le pays
  /// IP prime, même sous indicatif manuel mémorisé.
  void _suivrePaysDetecte() {
    if (!mounted || _paysEgliseChoisi) return;
    final iso =
        _paysTelephone.paysIp ??
        (_paysTelephone.source == SourcePaysConnexion.manuel
            ? null
            : _paysTelephone.iso);
    if (iso == null || iso == _paysIso) return;
    setState(() {
      _paysIso = iso;
      if (!_panneauPays) _paysNomController.text = indicatifParIso(iso).nom;
      final devise = deviseParPays[iso];
      if (devise != null) _deviseController.text = devise;
    });
  }

  void _suivreVille() {
    if (mounted && !_panneauVille) {
      setState(() => _panneauVille = true);
    }
  }

  @override
  void dispose() {
    _cityController.removeListener(_suivreVille);
    for (final c in [
      _churchNameController,
      _reduitController,
      _abreviationController,
      _ministereController,
      _cityController,
      _parentCodeController,
      _adminNameController,
      _adminEmailController,
      _adminPhoneController,
      _passwordController,
      _deviseController,
      _adresseController,
      _paysNomController,
    ]) {
      c.removeListener(_rafraichirApercu);
      c.dispose();
    }
    _cityController.removeListener(_suivreVille);
    _paysTelephone.removeListener(_suivrePaysDetecte);
    _paysTelephone.dispose();
    super.dispose();
  }

  String get _nomAffiche => nomAfficheEglise(
    nomComplet: _ministereController.text.trim(),
    nomTemple: _churchNameController.text.trim(),
    templeReduit: _reduitController.text.trim(),
    abreviation: _abreviationController.text.trim(),
    prefereTempleReduit: _prefereTempleReduit,
  );

  /// Affiliation déclarée, question neutre du pare-feu. Champ
  /// compact, choix dans un tiroir bas, espace maximisé.
  static const _choixAffiliation = [
    ('independante', 'Église indépendante'),
    ('annexe', 'Annexe'),
    ('inconnu', 'Je ne sais pas'),
  ];

  String get _affiliationAffichee => _annexe ? 'annexe' : _affiliation;

  String get _libelleAffiliation =>
      _choixAffiliation
          .firstWhere((choix) => choix.$1 == _affiliationAffichee)
          .$2;

  Future<void> _ouvrirTiroirAffiliation() async {
    final choisi = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: PaletteEsc.blanc,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (contexte) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: PaletteEsc.ligne,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Votre église fait partie d’un ministère ou d’un réseau ?',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 8),
                for (final choix in _choixAffiliation)
                  Material(
                    color: PaletteEsc.blanc,
                    child: InkWell(
                      key: Key('affiliation_choix_${choix.$1}'),
                      onTap: () => Navigator.of(contexte).pop(choix.$1),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 56),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                choix.$2,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15.5,
                                  fontWeight:
                                      _affiliationAffichee == choix.$1
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                            ),
                            if (_affiliationAffichee == choix.$1)
                              const IconeLucide(
                                nom: 'check',
                                taille: 22,
                                couleur: PaletteEsc.bleu,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
    );
    if (choisi != null && mounted) {
      setState(() => _affiliation = choisi);
    }
  }

  /// Choix du type, champ compact, tiroir bas. Configuration et
  /// vocabulaire séparés dès l'inscription. Satellite, même type
  /// que la racine, contrôle serveur à la demande.
  Future<void> _ouvrirTiroirTypeOrganisation() async {
    final choisi = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: PaletteEsc.blanc,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (contexte) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: PaletteEsc.ligne,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Que créez-vous ?',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 8),
                for (final choix in organisationsChretiennes)
                  Material(
                    color: PaletteEsc.blanc,
                    child: InkWell(
                      key: Key('type_organisation_choix_${choix.type}'),
                      onTap: () => Navigator.of(contexte).pop(choix.type),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 56),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    choix.libelle,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15.5,
                                      fontWeight:
                                          _typeOrganisation == choix.type
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                      color: PaletteEsc.texte,
                                    ),
                                  ),
                                  Text(
                                    choix.gouvernance,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12.5,
                                      color: PaletteEsc.texteSecondaire,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_typeOrganisation == choix.type)
                              const IconeLucide(
                                nom: 'check',
                                taille: 22,
                                couleur: PaletteEsc.bleu,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
    );
    if (choisi != null && mounted) {
      setState(() => _typeOrganisation = choisi);
    }
  }

  Widget _champTypeOrganisation() {
    return Material(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('champ_type_organisation'),
        onTap: _ouvrirTiroirTypeOrganisation,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PaletteEsc.ligne),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Type d’organisation',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    Text(
                      _organisation.libelle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    Text(
                      _organisation.gouvernance,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              const IconeLucide(
                nom: 'chevron-down',
                taille: 22,
                couleur: PaletteEsc.texteSecondaire,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _champAffiliation() {
    return Material(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('champ_affiliation'),
        onTap: _ouvrirTiroirAffiliation,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PaletteEsc.ligne),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Ministère ou réseau',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    Text(
                      _libelleAffiliation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ],
                ),
              ),
              const IconeLucide(
                nom: 'chevron-down',
                taille: 22,
                couleur: PaletteEsc.texteSecondaire,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Choix du logo, PNG ou JPG, 2 Mo maximum. Facultatif,
  /// identité propre gardée même affiliation en attente.
  Future<void> _choisirLogo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = result?.files.single;
      if (file == null) return;
      if (file.size > 2 * 1024 * 1024) {
        if (mounted) {
          setState(() => _error = 'Le logo doit peser 2 Mo au maximum.');
        }
        return;
      }
      if (file.bytes == null) {
        if (mounted) {
          setState(() => _error = 'Impossible de lire ce fichier.');
        }
        return;
      }
      setState(() {
        _logoBytes = file.bytes;
        _logoName = file.name;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Impossible de choisir cette image.');
      }
    }
  }

  Future<void> _register() async {
    if (!_age13Plus) {
      setState(() => _error = 'Compte réservé aux 13 ans et plus.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_cityController.text.trim().length < 2) {
      setState(() => _error = 'Commune ou ville requise.');
      return;
    }
    final codeTutelle = normaliserCodeEntree(_parentCodeController.text);
    if (codeTutelle.isNotEmpty &&
        typeCodeEntree(codeTutelle) != TypeCodeEntree.annexe) {
      setState(
        () =>
            _error =
                'Code tutelle inconnu. Corrige le code, ou laisse le champ vide.',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final etat = context.read<AppState>();
      // Mère absente, pleine ou attente, compte autonome complet.
      // Affiliation seulement différée, aucune fonction restreinte.
      // Création sans tutelle d’abord. La confirmation d’identité
      // de la mère exige une session admin, elle vient ensuite,
      // avant l’envoi de la demande seulement.
      final result = await etat.register(
        churchName:
            _annexe || _ministereController.text.trim().isEmpty
                ? _churchNameController.text.trim()
                : _ministereController.text.trim(),
        city: _cityController.text.trim(),
        churchPhone: null,
        adminName: _adminNameController.text.trim(),
        adminEmail: _adminEmailController.text.trim(),
        adminPhone:
            _adminPhoneController.text.trim().isEmpty
                ? null
                : identifiantConnexionCompose(
                  _paysTelephone.iso,
                  _adminPhoneController.text.trim(),
                ),
        password: _passwordController.text,
        parentCode: null,
        logoBase64: _logoBytes == null ? null : base64Encode(_logoBytes!),
        logoFilename: _logoName,
        packCapaciteGo: null,
        paysIso: _paysIso,
        country: indicatifParIso(_paysIso).nom,
        affiliation: _annexe ? 'annexe' : _affiliation,
        nomMinistere: _ministereController.text.trim(),
        nomTemple: _churchNameController.text.trim(),
        adresse: _adresseController.text.trim(),
        typeOrganisation: _typeOrganisation,
        age13Plus: _age13Plus,
      );
      try {
        await etat.api.updateProfil(
          churchId: result.church.id,
          name:
              _annexe || _ministereController.text.trim().isEmpty
                  ? null
                  : _ministereController.text.trim(),
          nomTemple: _churchNameController.text.trim(),
          templeReduit:
              _reduitController.text.trim().isEmpty
                  ? null
                  : _reduitController.text.trim(),
          abreviation:
              _abreviationController.text.trim().isEmpty
                  ? null
                  : _abreviationController.text.trim(),
          prefereTempleReduit: _prefereTempleReduit,
          commune: _cityController.text.trim(),
          paysIso: _paysIso,
          country: indicatifParIso(_paysIso).nom,
          devise:
              _deviseController.text.trim().isEmpty
                  ? null
                  : _deviseController.text.trim().toUpperCase(),
        );
      } catch (_) {
        // Compte créé, identité à compléter dans Identité du temple.
      }
      String? tutelle;
      if ((codeTutelle.isNotEmpty || _mereId != null) && mounted) {
        final confirme =
            _mereId != null && codeTutelle.isEmpty
                ? await showDialog<bool>(
                      context: context,
                      builder:
                          (dialogContext) => AlertDialog(
                            title: const Text('Demander la tutelle'),
                            content: Text(
                              '${_mereNom ?? ''}\nEn attente d’acceptation après envoi.',
                            ),
                            actions: [
                              TextButton(
                                onPressed:
                                    () =>
                                        Navigator.of(dialogContext).pop(false),
                                child: const Text('Retour'),
                              ),
                              FilledButton(
                                onPressed:
                                    () => Navigator.of(dialogContext).pop(true),
                                child: const Text('Envoyer la demande'),
                              ),
                            ],
                          ),
                    ) ??
                    false
                : await confirmerDemandeTutelle(context, codeTutelle);
        if (!mounted) return;
        if (confirme) {
          try {
            final demande = await etat.api.requestRattachement(
              parentCode: codeTutelle.isEmpty ? null : codeTutelle,
              parentChurchId: codeTutelle.isEmpty ? _mereId : null,
              codeTutelle: codeTutelle.isEmpty ? null : codeTutelle,
            );
            tutelle =
                'Demande envoyée à ${demande.egliseNom}, '
                'en attente d’acceptation.';
          } catch (e) {
            tutelle =
                'Demande non envoyée. ${messageErreurSimple(e)} '
                'Ton église fonctionne seule.';
          }
        } else {
          tutelle =
              'Demande non envoyée. Ton église fonctionne seule. '
              'Le code reste utilisable dans le Menu.';
        }
      }
      final telephone = _adminPhoneController.text.trim();
      if (telephone.isNotEmpty) {
        await _paysTelephone.marquerSucces(telephone);
      } else {
        await _paysTelephone.marquerSuccesPays(_paysIso);
      }
      if (!mounted) return;
      setState(() {
        _bienvenue = true;
        _bienvenueNom = _nomAffiche.isEmpty ? result.church.name : _nomAffiche;
        _bienvenueCode = result.church.code;
        _bienvenueCodeFidele = result.church.codeFidele;
        _bienvenueTutelle = tutelle;
      });
    } on ApiException catch (e) {
      if (e.code == 'pare_feu_ministere' && mounted) {
        final pareFeu = Map<String, dynamic>.from(
          e.data?['pare_feu'] as Map? ?? {},
        );
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder:
                (_) => PareFeuBlocageScreen(
                  pareFeu: pareFeu,
                  payload: {
                    'eglise': {
                      'name':
                          _ministereController.text.trim().isEmpty
                              ? _churchNameController.text.trim()
                              : _ministereController.text.trim(),
                      'city': _cityController.text.trim(),
                      'pays': _paysIso,
                      'country': indicatifParIso(_paysIso).nom,
                      'affiliation': _annexe ? 'annexe' : _affiliation,
                      'type_organisation': _typeOrganisation,
                      'nom_ministere': _ministereController.text.trim(),
                      'nom_temple': _churchNameController.text.trim(),
                      if (_adresseController.text.trim().isNotEmpty)
                        'adresse': _adresseController.text.trim(),
                    },
                    'admin': {
                      'full_name': _adminNameController.text.trim(),
                      'email': _adminEmailController.text.trim(),
                      if (_adminPhoneController.text.trim().isNotEmpty)
                        'phone': identifiantConnexionCompose(
                          _paysTelephone.iso,
                          _adminPhoneController.text.trim(),
                        ),
                      'password': _passwordController.text,
                    },
                    'channel': 'mobile',
                    'confirmation_13_ans_plus': _age13Plus,
                  },
                ),
          ),
        );
      } else if (mounted) {
        setState(() => _error = messageErreurConnexion(e));
      }
    } catch (e) {
      if (mounted) setState(() => _error = messageErreurConnexion(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _ligneBienvenue(String libelle, String valeur) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            libelle,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ),
        Flexible(
          child: Text(
            valeur,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _vueBienvenue() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteConnexionMaquette(
          auth: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  margin: const EdgeInsets.only(top: 8, bottom: 16),
                  decoration: const BoxDecoration(
                    color: PaletteEsc.bleuPale,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: IconeLucide(
                      nom: 'check',
                      taille: 34,
                      couleur: PaletteEsc.bleu,
                    ),
                  ),
                ),
              ),
              Center(child: _avatarEglise()),
              const SizedBox(height: 14),
              Text(
                _bienvenueNom,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_cityController.text.trim()}, '
                '${indicatifParIso(_paysIso).nom} · '
                '${_organisation.estEglise ? 'Compte créé, essai gratuit, 30 jours' : 'Compte créé, ${_organisation.libelle}'}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              const SizedBox(height: 12),
              _ligneBienvenue(
                _organisation.dirigeantPourNiveau(
                  _annexe ? 'satellite' : 'racine',
                ),
                _adminNameController.text.trim(),
              ),
              _ligneBienvenue(
                'Pays',
                '${drapeauPays(_paysIso)} ${indicatifParIso(_paysIso).nom}',
              ),
              if (_deviseController.text.trim().isNotEmpty)
                _ligneBienvenue('Devise', _deviseController.text.trim()),
              _ligneBienvenue(
                _organisation.estEglise ? 'Code église' : 'Code organisation',
                _bienvenueCode,
              ),
              if (_bienvenueCodeFidele != null &&
                  _bienvenueCodeFidele!.isNotEmpty)
                _ligneBienvenue(
                  _organisation.libelleCodeMembre,
                  _bienvenueCodeFidele!,
                ),
              if (_bienvenueTutelle != null)
                _ligneBienvenue('Tutelle', _bienvenueTutelle!),
              const SizedBox(height: 12),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BoutonConnexionMaquette(
          libelle:
              _annexe
                  ? (_organisation.estEglise
                      ? 'Ouvrir mon annexe'
                      : 'Ouvrir mon satellite')
                  : _organisation.libelleOuverture,
          onPressed:
              () => Navigator.of(context).popUntil((route) => route.isFirst),
        ),
      ],
    );
  }

  String get _nomApercu {
    final temple = _churchNameController.text.trim();
    if (temple.isEmpty) {
      return _organisation.libellePossessif;
    }
    if (temple.length <= 24) return temple;
    final reduit = _reduitController.text.trim();
    final abreviation = _abreviationController.text.trim();
    if (_prefereTempleReduit && reduit.isNotEmpty) return reduit;
    if (!_prefereTempleReduit && abreviation.isNotEmpty) return abreviation;
    return reduit.isNotEmpty ? reduit : temple;
  }

  String get _initiales {
    final mots = _nomApercu.split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
    return mots.take(2).map((m) => m[0].toUpperCase()).join();
  }

  Widget _avatarEglise() {
    return Container(
      width: 40,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: PaletteEsc.bleu,
        borderRadius: BorderRadius.circular(11),
      ),
      child:
          _logoBytes == null
              ? Center(
                child: Text(
                  _initiales.isEmpty ? 'ME' : _initiales,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.blanc,
                  ),
                ),
              )
              : Image.memory(_logoBytes!, fit: BoxFit.cover),
    );
  }

  void _choisirPays(IndicatifPays pays) {
    _paysEgliseChoisi = true;
    setState(() {
      _paysIso = pays.iso;
      _paysNomController.text = pays.nom;
      _panneauPays = false;
      _requetePays = '';
      final devise = deviseParPays[pays.iso];
      if (devise != null) _deviseController.text = devise;
    });
    if (_paysTelephone.source != SourcePaysConnexion.manuel) {
      _paysTelephone.definirDepuisPays(pays.iso);
    }
  }

  Widget _champPays() {
    final pays = filtrerPays(_requetePays).take(60).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Pays',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _paysNomController,
          textCapitalization: TextCapitalization.none,
          autocorrect: false,
          onTap: () => setState(() => _panneauPays = true),
          onChanged:
              (v) => setState(() {
                _requetePays = v;
                _panneauPays = true;
              }),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texte,
          ),
          decoration: InputDecoration(
            hintText: 'Rechercher un pays',
            prefixIcon: SizedBox(
              width: 52,
              child: Center(
                child: Text(
                  drapeauPays(_paysIso),
                  style: const TextStyle(fontSize: 20),
                ),
              ),
            ),
            filled: true,
            fillColor: PaletteEsc.blanc,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
          ),
        ),
        if (_panneauPays)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: PaletteEsc.ligne),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: pays.length,
                separatorBuilder:
                    (_, _) => const Divider(height: 1, color: PaletteEsc.ligne),
                itemBuilder: (context, i) {
                  final choix = pays[i];
                  return Material(
                    color:
                        choix.iso == _paysIso
                            ? PaletteEsc.bleuPale
                            : PaletteEsc.blanc,
                    child: InkWell(
                      onTap: () => _choisirPays(choix),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Text(
                              drapeauPays(choix.iso),
                              style: const TextStyle(fontSize: 20),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                choix.nom,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                            ),
                            Text(
                              choix.indicatif,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _champVille() {
    final q = _cityController.text.trim().toLowerCase();
    final villes =
        villesPourPays(
          _paysIso,
        ).where((v) => q.isEmpty || v.toLowerCase().contains(q)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChampTexteConnexion(
          controller: _cityController,
          libelle: 'Commune ou ville',
          aide: 'Commune ou ville',
          action: TextInputAction.next,
        ),
        if (_panneauVille && villes.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: PaletteEsc.ligne),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: villes.length,
                separatorBuilder:
                    (_, _) => const Divider(height: 1, color: PaletteEsc.ligne),
                itemBuilder:
                    (context, i) => Material(
                      color: PaletteEsc.blanc,
                      child: InkWell(
                        onTap:
                            () => setState(() {
                              _cityController.text = villes[i];
                              _panneauVille = false;
                            }),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            villes[i],
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final villeApercu = _cityController.text.trim();
    final templeLong = _churchNameController.text.trim().length > 24;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      body: SafeArea(
        child: Column(
          children: [
            BarreRetourConnexion(
              titre:
                  _bienvenue
                      ? 'Bienvenue'
                      : (_annexe
                          ? (_organisation.estEglise
                              ? _organisation.libelleNouveauSatellite
                              : 'Nouveau satellite')
                          : (_organisation.estEglise
                              ? 'Créer une organisation'
                              : _organisation.libelleCreation)),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child:
                        _bienvenue
                            ? _vueBienvenue()
                            : Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: PaletteEsc.bleuPale,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const IconeLucide(
                                            nom: 'check',
                                            taille: 16,
                                            couleur: PaletteEsc.bleuFonce,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _organisation.estEglise
                                                ? 'Essai gratuit, 30 jours, sans carte'
                                                : _typeOrganisation == 'cellule'
                                                ? 'Gratuit, stockage payé seulement'
                                                : 'Proposition, facturation désactivée',
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: PaletteEsc.bleuFonce,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  CarteConnexionMaquette(
                                    auth: false,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _champTypeOrganisation(),
                                        const SizedBox(height: 12),
                                        if (_organisation.estEglise) ...[
                                          _champAffiliation(),
                                          const SizedBox(height: 12),
                                        ],
                                        if (!_bienvenue &&
                                            _organisation
                                                .peutAvoirSatellites) ...[
                                          RechercheEgliseSmart(
                                            libelle:
                                                _organisation.estEglise
                                                    ? 'Code ou ministère'
                                                    : 'Code ou racine',
                                            boutonPrincipal: false,
                                            onTemple: (ministere, temple) {
                                              setState(() {
                                                _mereId =
                                                    temple['id'] as String?;
                                                _mereNom =
                                                    '${ministere['nom'] ?? ''}';
                                                _ministereController.text =
                                                    _mereNom!;
                                                final code =
                                                    ministere['code_tutelle']
                                                        as String?;
                                                if (code != null &&
                                                    code.isNotEmpty) {
                                                  _parentCodeController.text =
                                                      code;
                                                }
                                              });
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 11,
                                          ),
                                          margin: const EdgeInsets.only(
                                            bottom: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PaletteEsc.surface,
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              _avatarEglise(),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      _nomApercu,
                                                      style: const TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 15.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: PaletteEsc.texte,
                                                      ),
                                                    ),
                                                    Text(
                                                      villeApercu.isEmpty
                                                          ? 'Aperçu'
                                                          : villeApercu,
                                                      style: const TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 12.5,
                                                        color:
                                                            PaletteEsc
                                                                .texteSecondaire,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Material(
                                          color: PaletteEsc.surface,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: _choisirLogo,
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minHeight: 64,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 10,
                                                  ),
                                              margin: const EdgeInsets.only(
                                                bottom: 12,
                                              ),
                                              child: Row(
                                                children: [
                                                  _avatarEglise(),
                                                  const SizedBox(width: 12),
                                                  const Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Text(
                                                          'Logo',
                                                          style: TextStyle(
                                                            fontFamily: 'Inter',
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color:
                                                                PaletteEsc
                                                                    .texte,
                                                          ),
                                                        ),
                                                        Text(
                                                          'Choisir une image',
                                                          style: TextStyle(
                                                            fontFamily: 'Inter',
                                                            fontSize: 12.5,
                                                            color:
                                                                PaletteEsc
                                                                    .texteSecondaire,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        ChampTexteConnexion(
                                          controller: _ministereController,
                                          libelle: _organisation.nomComplet,
                                          aide: 'Nom officiel',
                                          action: TextInputAction.next,
                                        ),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    _organisation.nomLieu,
                                                    style: const TextStyle(
                                                      fontFamily: 'Inter',
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          PaletteEsc
                                                              .texteSecondaire,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  '${_churchNameController.text.trim().length}/24',
                                                  style: TextStyle(
                                                    fontFamily: 'Inter',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        templeLong
                                                            ? PaletteEsc.rouge
                                                            : PaletteEsc
                                                                .texteSecondaire,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            TextFormField(
                                              controller: _churchNameController,
                                              textInputAction:
                                                  TextInputAction.next,
                                              textCapitalization:
                                                  TextCapitalization.words,
                                              onChanged: (v) {
                                                if (v.trim().length > 24 &&
                                                    (_reduitController.text
                                                            .trim()
                                                            .isEmpty ||
                                                        _reduitAutomatique)) {
                                                  _reduitAutomatique = true;
                                                  _reduitController.text =
                                                      v
                                                          .trim()
                                                          .substring(0, 24)
                                                          .trim();
                                                }
                                                setState(() {});
                                              },
                                              validator:
                                                  (v) =>
                                                      (v == null ||
                                                              v.trim().length <
                                                                  2)
                                                          ? 'Nom requis (2 caractères minimum).'
                                                          : null,
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 16,
                                                color: PaletteEsc.texte,
                                              ),
                                              decoration: InputDecoration(
                                                hintText:
                                                    _organisation.estEglise
                                                        ? 'Temple Shalom'
                                                        : 'Nom du siège',
                                                filled: true,
                                                fillColor: PaletteEsc.blanc,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 13,
                                                    ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  borderSide: const BorderSide(
                                                    color: PaletteEsc.ligne,
                                                  ),
                                                ),
                                                enabledBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      borderSide:
                                                          const BorderSide(
                                                            color:
                                                                PaletteEsc
                                                                    .ligne,
                                                          ),
                                                    ),
                                                focusedBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      borderSide:
                                                          const BorderSide(
                                                            color:
                                                                PaletteEsc.bleu,
                                                            width: 1.5,
                                                          ),
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                          ],
                                        ),
                                        if (templeLong) ...[
                                          ChampTexteConnexion(
                                            controller: _reduitController,
                                            libelle: 'Nom réduit',
                                            aide:
                                                _organisation.estEglise
                                                    ? 'Temple Shalom'
                                                    : 'Nom réduit',
                                            action: TextInputAction.next,
                                          ),
                                          ChampTexteConnexion(
                                            controller: _abreviationController,
                                            libelle: 'Abréviation',
                                            aide: 'MEIPP',
                                            action: TextInputAction.next,
                                          ),
                                          Container(
                                            padding: const EdgeInsets.all(4),
                                            margin: const EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              color: PaletteEsc.surface,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                for (final choix in const [
                                                  (true, 'Temple réduit'),
                                                  (false, 'Abréviation'),
                                                ])
                                                  Expanded(
                                                    child: Material(
                                                      color:
                                                          _prefereTempleReduit ==
                                                                  choix.$1
                                                              ? PaletteEsc.bleu
                                                              : Colors
                                                                  .transparent,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            9,
                                                          ),
                                                      child: InkWell(
                                                        onTap:
                                                            () => setState(
                                                              () =>
                                                                  _prefereTempleReduit =
                                                                      choix.$1,
                                                            ),
                                                        child: Container(
                                                          constraints:
                                                              const BoxConstraints(
                                                                minHeight: 44,
                                                              ),
                                                          alignment:
                                                              Alignment.center,
                                                          child: Text(
                                                            choix.$2,
                                                            style: TextStyle(
                                                              fontFamily:
                                                                  'Inter',
                                                              fontSize: 13.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color:
                                                                  _prefereTempleReduit ==
                                                                          choix
                                                                              .$1
                                                                      ? PaletteEsc
                                                                          .blanc
                                                                      : PaletteEsc
                                                                          .texteSecondaire,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        _champPays(),
                                        GestureDetector(
                                          onTap:
                                              () => setState(
                                                () => _panneauVille = true,
                                              ),
                                          child: _champVille(),
                                        ),
                                        ChampTexteConnexion(
                                          controller: _adresseController,
                                          libelle: 'Adresse',
                                          aide: 'Quartier, rue, repère',
                                          action: TextInputAction.next,
                                        ),
                                        ChampTexteConnexion(
                                          controller: _deviseController,
                                          libelle: 'Devise',
                                          aide: 'FCFA',
                                          action: TextInputAction.next,
                                        ),
                                        ChampTexteConnexion(
                                          controller: _adminNameController,
                                          libelle: _organisation
                                              .dirigeantPourNiveau(
                                                _annexe
                                                    ? 'satellite'
                                                    : 'racine',
                                              ),
                                          aide: 'Nom du dirigeant',
                                          action: TextInputAction.next,
                                          validateur:
                                              (v) =>
                                                  (v == null ||
                                                          v.trim().length < 2)
                                                      ? 'Écris le nom du dirigeant.'
                                                      : null,
                                        ),
                                        ChampTexteConnexion(
                                          controller: _adminEmailController,
                                          libelle: 'Courriel',
                                          aide: 'courriel@exemple.ci',
                                          clavier: TextInputType.emailAddress,
                                          action: TextInputAction.next,
                                          validateur: (v) {
                                            final texte = (v ?? '').trim();
                                            if (!RegExp(
                                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                            ).hasMatch(texte)) {
                                              return 'Vérifie ton courriel.';
                                            }
                                            return null;
                                          },
                                        ),
                                        ChampIdentifiantConnexion(
                                          controller: _adminPhoneController,
                                          pays: _paysTelephone,
                                          libelle: 'Téléphone',
                                          telephoneSeul: true,
                                          facultatif: true,
                                        ),
                                        ChampTexteConnexion(
                                          controller: _passwordController,
                                          libelle: 'Mot de passe',
                                          aide: '8 caractères minimum',
                                          masque: true,
                                          action: TextInputAction.next,
                                          autofill: const [
                                            AutofillHints.newPassword,
                                          ],
                                          validateur:
                                              (v) =>
                                                  (v == null || v.length < 8)
                                                      ? '8 caractères minimum.'
                                                      : null,
                                        ),
                                        if (_annexeInitiale)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 11,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    'Rattachement',
                                                    style: TextStyle(
                                                      fontFamily: 'Inter',
                                                      fontSize: 14.5,
                                                      color:
                                                          PaletteEsc
                                                              .texteSecondaire,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  'Après confirmation',
                                                  style: TextStyle(
                                                    fontFamily: 'Inter',
                                                    fontSize: 14.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: PaletteEsc.texte,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        Material(
                                          type: MaterialType.transparency,
                                          child: CheckboxListTile(
                                            key: const Key('age_13_plus'),
                                            contentPadding: EdgeInsets.zero,
                                            controlAffinity:
                                                ListTileControlAffinity.leading,
                                            value: _age13Plus,
                                            onChanged:
                                                (v) => setState(
                                                  () => _age13Plus = v ?? false,
                                                ),
                                            title: const Text(
                                              'J’ai 13 ans ou plus',
                                            ),
                                          ),
                                        ),
                                        if (_error != null)
                                          ErreurConnexionMaquette(
                                            message: _error!,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  BoutonConnexionMaquette(
                                    libelle:
                                        _loading
                                            ? 'Création…'
                                            : (_annexe
                                                ? (_organisation.estEglise
                                                    ? 'Créer mon annexe'
                                                    : 'Créer mon satellite')
                                                : _organisation
                                                    .libelleBoutonCreation),
                                    onPressed: _loading ? null : _register,
                                  ),
                                ],
                              ),
                            ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
