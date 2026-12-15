import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../widgets/logo_app.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Sous-titre des entrées Réglages, membre, admin et plateforme.
/// Libellé biométrie seulement si l'appareil la rapporte.
String sousTitreVerrouillage(VerrouillageSecurite? service) {
  if (service == null) return 'Code sur cet appareil';
  if (service.actif) {
    return 'Activé, ${service.methode.libelle}, '
        'après ${service.delai.libelle.toLowerCase()}';
  }
  final biometrie = service.typeBiometrie.methode;
  return biometrie != null
      ? 'Code ou ${biometrie.libelle}'
      : 'Code sur cet appareil';
}

/// Écran des réglages du verrouillage. Le service vient de la
/// racine de l'application, un service local ne sert que hors
/// application complète, par exemple dans un test d'écran isolé.
Widget ecranReglagesVerrouillage(VerrouillageSecurite? service) {
  if (service != null) return const ReglagesVerrouillageScreen();
  return ChangeNotifierProvider(
    create: (_) => VerrouillageSecurite(),
    child: const ReglagesVerrouillageScreen(),
  );
}

/// Écran de verrouillage (lot 5) : fond blanc pur, logo aux coins
/// transparents, bleu seul accent, aucune flèche de retour, retour
/// système bloqué, boutons d'au moins 44 px. Le code est toujours
/// proposé : si Face ID ou Empreinte échoue, on retombe sur le code.
/// Aucun bouton biométrie ne s'affiche si l'appareil ne la rapporte
/// pas réellement. Secours : le mot de passe du compte, vérifié par
/// l'API existante.
class EcranVerrouillage extends StatefulWidget {
  const EcranVerrouillage({
    super.key,
    required this.service,
    required this.onDeverrouille,
    this.verifierMotDePasse,
  });

  final VerrouillageSecurite service;
  final VoidCallback onDeverrouille;

  /// Vérifie le mot de passe du compte, lève une erreur lisible si
  /// refusé. Par défaut, la connexion API existante du compte
  /// courant. Injecté dans les tests.
  final Future<void> Function(String motDePasse)? verifierMotDePasse;

  @override
  State<EcranVerrouillage> createState() => _EcranVerrouillageState();
}

class _EcranVerrouillageState extends State<EcranVerrouillage> {
  String? _erreur;
  bool _secoursOuvert = false;
  bool _secoursEnCours = false;
  int _saisie = 0;
  Timer? _minuteur;

  VerrouillageSecurite get _service => widget.service;

  bool get _biometrieProposee =>
      _service.methode != MethodeDeverrouillage.code &&
      _service.typeBiometrie.methode == _service.methode;

  @override
  void initState() {
    super.initState();
    _service.addListener(_rafraichir);
    // Choix biométrique : tentative dès l'ouverture, repli code en
    // cas d'échec, le pavé du code reste visible dessous.
    if (_biometrieProposee) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tenterBiometrie());
    }
    _majMinuteur();
  }

  /// Minuteur du compte à rebours, seulement pendant un blocage.
  void _majMinuteur() {
    if (_service.bloque && _minuteur == null) {
      _minuteur = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (!_service.bloque) _majMinuteur();
      });
    } else if (!_service.bloque && _minuteur != null) {
      _minuteur?.cancel();
      _minuteur = null;
    }
  }

  @override
  void dispose() {
    _service.removeListener(_rafraichir);
    _minuteur?.cancel();
    super.dispose();
  }

  void _rafraichir() {
    _majMinuteur();
    if (mounted) setState(() {});
  }

  Future<void> _tenterBiometrie() async {
    final reconnu = await _service.tenterBiometrie();
    if (!mounted) return;
    if (reconnu) {
      widget.onDeverrouille();
    } else {
      setState(() {
        _erreur =
            '${_service.methode.libelle} n’a pas abouti. Entrez votre code.';
      });
    }
  }

  Future<void> _codeComplet(String code) async {
    final resultat = await _service.verifierCode(code);
    if (!mounted) return;
    switch (resultat) {
      case ResultatCode.correct:
        widget.onDeverrouille();
      case ResultatCode.incorrect:
        setState(() {
          _erreur = 'Code incorrect.';
          _saisie++;
        });
      case ResultatCode.bloque:
        setState(() {
          _erreur = null;
          _saisie++;
        });
    }
  }

  Future<void> _secours(String motDePasse) async {
    setState(() {
      _secoursEnCours = true;
      _erreur = null;
    });
    try {
      final verifier =
          widget.verifierMotDePasse ??
          context.read<AppState>().verifierMotDePasseCompte;
      await verifier(motDePasse);
      await _service.reinitialiserEchecsApresSecours();
      if (!mounted) return;
      widget.onDeverrouille();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _secoursEnCours = false;
        _erreur = e.toString();
      });
    }
  }

  String get _texteAttente {
    final secondes = _service.attenteRestante.inSeconds + 1;
    if (secondes < 60) return 'Trop d’échecs. Réessayez dans $secondes s.';
    final minutes = (secondes / 60).ceil();
    return 'Trop d’échecs. Réessayez dans $minutes min.';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LogoApp(taille: 72),
                    const SizedBox(height: 16),
                    const Text(
                      'e-System Church',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Application verrouillée',
                      style: TextStyle(
                        fontSize: 15,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_service.bloque)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          _texteAttente,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: PaletteEsc.rouge,
                          ),
                        ),
                      )
                    else if (_erreur != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          _erreur!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: PaletteEsc.rouge,
                          ),
                        ),
                      ),
                    if (_secoursOuvert)
                      _FormulaireSecours(
                        enCours: _secoursEnCours,
                        onValider: _secours,
                        onRetourCode:
                            () => setState(() {
                              _secoursOuvert = false;
                              _erreur = null;
                            }),
                      )
                    else ...[
                      SaisieCodePin(
                        key: ValueKey(_saisie),
                        actif: !_service.bloque,
                        onCodeComplet: _codeComplet,
                      ),
                      if (_biometrieProposee) ...[
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: _tenterBiometrie,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(220, 48),
                            foregroundColor: PaletteEsc.bleu,
                            side: const BorderSide(color: PaletteEsc.bleu),
                          ),
                          child: Text(_service.methode.libelle),
                        ),
                      ],
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed:
                            () => setState(() {
                              _secoursOuvert = true;
                              _erreur = null;
                            }),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(220, 48),
                          foregroundColor: PaletteEsc.bleu,
                        ),
                        child: const Text('Mot de passe du compte'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Secours par le mot de passe du compte, vérifié par l'API.
class _FormulaireSecours extends StatefulWidget {
  const _FormulaireSecours({
    required this.enCours,
    required this.onValider,
    required this.onRetourCode,
  });

  final bool enCours;
  final Future<void> Function(String motDePasse) onValider;
  final VoidCallback onRetourCode;

  @override
  State<_FormulaireSecours> createState() => _FormulaireSecoursState();
}

class _FormulaireSecoursState extends State<_FormulaireSecours> {
  final _controleur = TextEditingController();
  bool _visible = false;

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controleur,
          obscureText: !_visible,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(
            labelText: 'Mot de passe du compte',
            suffixIcon: IconButton(
              icon: Icon(
                _visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              tooltip: _visible ? 'Masquer' : 'Afficher',
              onPressed: () => setState(() => _visible = !_visible),
            ),
          ),
          onSubmitted: (valeur) {
            if (valeur.isNotEmpty && !widget.enCours) widget.onValider(valeur);
          },
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed:
              widget.enCours
                  ? null
                  : () {
                    if (_controleur.text.isNotEmpty) {
                      widget.onValider(_controleur.text);
                    }
                  },
          style: FilledButton.styleFrom(
            minimumSize: const Size(220, 48),
            backgroundColor: PaletteEsc.bleu,
            foregroundColor: PaletteEsc.blanc,
          ),
          child: Text(widget.enCours ? 'Vérification…' : 'Déverrouiller'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: widget.onRetourCode,
          style: TextButton.styleFrom(
            minimumSize: const Size(220, 48),
            foregroundColor: PaletteEsc.bleu,
          ),
          child: const Text('Code'),
        ),
      ],
    );
  }
}

/// Pavé de saisie du code : points de progression, chiffres en
/// boutons d'au moins 44 px, effacement. Le code complet part dès
/// le dernier chiffre.
class SaisieCodePin extends StatefulWidget {
  const SaisieCodePin({
    super.key,
    required this.onCodeComplet,
    this.actif = true,
  });

  final ValueChanged<String> onCodeComplet;
  final bool actif;

  @override
  State<SaisieCodePin> createState() => _SaisieCodePinState();
}

class _SaisieCodePinState extends State<SaisieCodePin> {
  String _code = '';

  void _chiffre(String chiffre) {
    if (!widget.actif || _code.length >= longueurCodePin) return;
    setState(() => _code += chiffre);
    if (_code.length == longueurCodePin) {
      widget.onCodeComplet(_code);
    }
  }

  void _effacer() {
    if (_code.isEmpty) return;
    setState(() => _code = _code.substring(0, _code.length - 1));
  }

  Widget _touche(String libelle, VoidCallback? onPressed, {IconData? icone}) {
    return SizedBox(
      width: 72,
      height: 56,
      child: TextButton(
        onPressed: widget.actif ? onPressed : null,
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: PaletteEsc.texte,
          shape: const CircleBorder(),
        ),
        child:
            icone != null
                ? Icon(icone, size: 24)
                : Text(libelle, style: const TextStyle(fontSize: 24)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < longueurCodePin; i++)
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color:
                      i < _code.length
                          ? PaletteEsc.bleu
                          : PaletteEsc.boutonSecondaire,
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        for (final ligne in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final chiffre in ligne)
                _touche(chiffre, () => _chiffre(chiffre)),
            ],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 72, height: 56),
            _touche('0', () => _chiffre('0')),
            _touche('Effacer', _effacer, icone: Icons.backspace_outlined),
          ],
        ),
      ],
    );
  }
}

/// Réglages du verrouillage de sécurité, même écran pour le membre,
/// l'admin d'église et la plateforme : activation, choix Face ID,
/// Empreinte ou Code selon la disponibilité réelle de l'appareil,
/// délai, changement de code, désactivation. Le code actuel ou le
/// mot de passe du compte est demandé avant tout changement sensible.
class ReglagesVerrouillageScreen extends StatefulWidget {
  const ReglagesVerrouillageScreen({super.key});

  @override
  State<ReglagesVerrouillageScreen> createState() =>
      _ReglagesVerrouillageScreenState();
}

enum _Etape {
  accueil,
  creerCode,
  confirmerCode,
  verifierActuel,
  nouveauCode,
  confirmerNouveauCode,
}

enum _ActionApresVerification {
  changerCode,
  desactiver,
  changerMethode,
  changerDelai,
}

class _ReglagesVerrouillageScreenState
    extends State<ReglagesVerrouillageScreen> {
  _Etape _etape = _Etape.accueil;
  MethodeDeverrouillage _methodeChoisie = MethodeDeverrouillage.code;
  DelaiVerrouillage _delaiChoisi = DelaiVerrouillage.cinqMinutes;
  String? _premierCode;
  String? _erreur;
  _ActionApresVerification _actionApresVerification =
      _ActionApresVerification.changerCode;
  MethodeDeverrouillage? _methodeEnAttente;
  DelaiVerrouillage? _delaiEnAttente;
  int _saisie = 0;

  VerrouillageSecurite get _service => context.read<VerrouillageSecurite>();

  void _revenirAccueil() => setState(() {
    _etape = _Etape.accueil;
    _premierCode = null;
    _erreur = null;
    _methodeEnAttente = null;
    _delaiEnAttente = null;
    _saisie++;
  });

  void _demanderVerification(_ActionApresVerification action) {
    setState(() {
      _actionApresVerification = action;
      _etape = _Etape.verifierActuel;
      _erreur = null;
      _saisie++;
    });
  }

  Future<void> _executerApresVerification() async {
    switch (_actionApresVerification) {
      case _ActionApresVerification.desactiver:
        await _service.desactiver();
        if (!mounted) return;
        _revenirAccueil();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verrouillage de sécurité désactivé.')),
        );
      case _ActionApresVerification.changerMethode:
        final methode = _methodeEnAttente;
        if (methode == null) {
          _revenirAccueil();
          return;
        }
        if (methode != MethodeDeverrouillage.code) {
          final confirme = await _service.confirmerBiometrie(methode);
          if (!mounted) return;
          if (!confirme) {
            _revenirAccueil();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${methode.libelle} non confirmé.')),
            );
            return;
          }
        }
        await _service.definirMethode(methode);
        if (!mounted) return;
        _revenirAccueil();
      case _ActionApresVerification.changerDelai:
        final delai = _delaiEnAttente;
        if (delai != null) await _service.definirDelai(delai);
        if (!mounted) return;
        _revenirAccueil();
      case _ActionApresVerification.changerCode:
        setState(() {
          _etape = _Etape.nouveauCode;
          _erreur = null;
          _saisie++;
        });
    }
  }

  Future<void> _codeSaisi(String code) async {
    switch (_etape) {
      case _Etape.creerCode:
        setState(() {
          _premierCode = code;
          _etape = _Etape.confirmerCode;
          _erreur = null;
          _saisie++;
        });
      case _Etape.confirmerCode:
        if (code != _premierCode) {
          setState(() {
            _erreur = 'Les deux codes ne correspondent pas.';
            _etape = _Etape.creerCode;
            _premierCode = null;
            _saisie++;
          });
          return;
        }
        if (_methodeChoisie != MethodeDeverrouillage.code) {
          final confirme = await _service.confirmerBiometrie(_methodeChoisie);
          if (!mounted) return;
          if (!confirme) {
            setState(() {
              _erreur = '${_methodeChoisie.libelle} non confirmé. Réessayez.';
              _etape = _Etape.creerCode;
              _premierCode = null;
              _saisie++;
            });
            return;
          }
        }
        await _service.activer(
          code: code,
          delai: _delaiChoisi,
          methode: _methodeChoisie,
        );
        if (!mounted) return;
        _revenirAccueil();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verrouillage de sécurité activé.')),
        );
      case _Etape.verifierActuel:
        final resultat = await _service.verifierCode(code);
        if (!mounted) return;
        if (resultat != ResultatCode.correct) {
          setState(() {
            _erreur =
                resultat == ResultatCode.bloque
                    ? 'Trop d’échecs. Réessayez plus tard, ou utilisez le mot de passe du compte.'
                    : 'Code incorrect.';
            _saisie++;
          });
          return;
        }
        await _executerApresVerification();
      case _Etape.nouveauCode:
        setState(() {
          _premierCode = code;
          _etape = _Etape.confirmerNouveauCode;
          _erreur = null;
          _saisie++;
        });
      case _Etape.confirmerNouveauCode:
        if (code != _premierCode) {
          setState(() {
            _erreur = 'Les deux codes ne correspondent pas.';
            _etape = _Etape.nouveauCode;
            _premierCode = null;
            _saisie++;
          });
          return;
        }
        await _service.changerCode(code);
        if (!mounted) return;
        _revenirAccueil();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Code changé.')));
      case _Etape.accueil:
        break;
    }
  }

  /// Secours dans les réglages : code oublié, le mot de passe du
  /// compte vérifié par l'API autorise le changement ou la
  /// désactivation.
  Future<void> _secoursMotDePasse() async {
    final controleur = TextEditingController();
    final motDePasse = await showDialog<String>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Mot de passe du compte'),
            content: TextField(
              controller: controleur,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(
                labelText: 'Mot de passe du compte',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(controleur.text),
                style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
                child: const Text('Vérifier'),
              ),
            ],
          ),
    );
    if (motDePasse == null || motDePasse.isEmpty || !mounted) return;
    try {
      await context.read<AppState>().verifierMotDePasseCompte(motDePasse);
      await _service.reinitialiserEchecsApresSecours();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = e.toString());
      return;
    }
    if (!mounted) return;
    await _executerApresVerification();
  }

  Widget _choixMethode(VerrouillageSecurite service) {
    final biometrie = service.typeBiometrie.methode;
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          label: const Text('Code'),
          selected: _methodeChoisie == MethodeDeverrouillage.code,
          onSelected:
              (_) =>
                  setState(() => _methodeChoisie = MethodeDeverrouillage.code),
        ),
        // Face ID ou Empreinte seulement si l'appareil le rapporte.
        if (biometrie != null)
          ChoiceChip(
            label: Text(biometrie.libelle),
            selected: _methodeChoisie == biometrie,
            onSelected: (_) => setState(() => _methodeChoisie = biometrie),
          ),
      ],
    );
  }

  Widget _choixDelai({
    required DelaiVerrouillage valeur,
    required ValueChanged<DelaiVerrouillage> onChoisi,
  }) {
    return Wrap(
      spacing: 8,
      children: [
        for (final delai in DelaiVerrouillage.values)
          ChoiceChip(
            label: Text(delai.libelle),
            selected: valeur == delai,
            onSelected: (_) => onChoisi(delai),
          ),
      ],
    );
  }

  String get _titreEtape => switch (_etape) {
    _Etape.creerCode => 'Créez votre code',
    _Etape.confirmerCode => 'Confirmez votre code',
    _Etape.verifierActuel => 'Entrez votre code actuel',
    _Etape.nouveauCode => 'Nouveau code',
    _Etape.confirmerNouveauCode => 'Confirmez le nouveau code',
    _Etape.accueil => 'Verrouillage de sécurité',
  };

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VerrouillageSecurite>();
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Verrouillage de sécurité')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child:
                  _etape == _Etape.accueil
                      ? _accueil(service)
                      : Column(
                        children: [
                          Text(
                            _titreEtape,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.texte,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (_erreur != null) ...[
                            Text(
                              _erreur!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: PaletteEsc.rouge),
                            ),
                            const SizedBox(height: 16),
                          ],
                          SaisieCodePin(
                            key: ValueKey(_saisie),
                            onCodeComplet: _codeSaisi,
                          ),
                          if (_etape == _Etape.verifierActuel)
                            TextButton(
                              onPressed: _secoursMotDePasse,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(220, 48),
                                foregroundColor: PaletteEsc.bleu,
                              ),
                              child: const Text('Mot de passe du compte'),
                            ),
                          TextButton(
                            onPressed: _revenirAccueil,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(220, 48),
                              foregroundColor: PaletteEsc.bleu,
                            ),
                            child: const Text('Annuler'),
                          ),
                        ],
                      ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _accueil(VerrouillageSecurite service) {
    if (!service.actif) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Protégez l’application sur cet appareil. Elle se '
            'verrouille à l’ouverture et au retour d’arrière-plan, '
            'après le délai choisi. Le mot de passe du compte reste '
            'le secours si vous oubliez le code.',
            style: TextStyle(fontSize: 14, color: PaletteEsc.texte),
          ),
          const SizedBox(height: 24),
          const Text(
            'Déverrouillage',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          _choixMethode(service),
          if (service.typeBiometrie == TypeBiometrie.aucune) ...[
            const SizedBox(height: 8),
            const Text(
              'La biométrie n’est pas disponible sur cet appareil '
              'pour le moment. Le code protège l’application.',
              style: TextStyle(fontSize: 13, color: PaletteEsc.texteSecondaire),
            ),
          ],
          const SizedBox(height: 24),
          const Text(
            'Verrouiller après',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          _choixDelai(
            valeur: _delaiChoisi,
            onChoisi: (delai) => setState(() => _delaiChoisi = delai),
          ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed:
                () => setState(() {
                  _etape = _Etape.creerCode;
                  _erreur = null;
                  _saisie++;
                }),
            style: FilledButton.styleFrom(
              minimumSize: const Size(220, 48),
              backgroundColor: PaletteEsc.bleu,
              foregroundColor: PaletteEsc.blanc,
            ),
            child: const Text('Activer'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Activé. Déverrouillage par ${service.methode.libelle}, '
          'verrouillage après ${service.delai.libelle.toLowerCase()}.',
          style: const TextStyle(fontSize: 14, color: PaletteEsc.texte),
        ),
        const SizedBox(height: 24),
        const Text(
          'Déverrouillage',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Code'),
              selected: service.methode == MethodeDeverrouillage.code,
              onSelected: (_) {
                if (service.methode == MethodeDeverrouillage.code) return;
                _methodeEnAttente = MethodeDeverrouillage.code;
                _demanderVerification(_ActionApresVerification.changerMethode);
              },
            ),
            if (service.typeBiometrie.methode != null)
              ChoiceChip(
                label: Text(service.typeBiometrie.methode!.libelle),
                selected: service.methode == service.typeBiometrie.methode,
                onSelected: (_) {
                  if (service.methode == service.typeBiometrie.methode) {
                    return;
                  }
                  _methodeEnAttente = service.typeBiometrie.methode;
                  _demanderVerification(
                    _ActionApresVerification.changerMethode,
                  );
                },
              ),
          ],
        ),
        if (service.typeBiometrie == TypeBiometrie.aucune) ...[
          const SizedBox(height: 8),
          const Text(
            'La biométrie n’est pas disponible sur cet appareil '
            'pour le moment. Le code protège l’application.',
            style: TextStyle(fontSize: 13, color: PaletteEsc.texteSecondaire),
          ),
        ],
        const SizedBox(height: 24),
        const Text(
          'Verrouiller après',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        _choixDelai(
          valeur: service.delai,
          onChoisi: (delai) {
            if (delai == service.delai) return;
            _delaiEnAttente = delai;
            _demanderVerification(_ActionApresVerification.changerDelai);
          },
        ),
        const SizedBox(height: 32),
        OutlinedButton(
          onPressed:
              () => _demanderVerification(_ActionApresVerification.changerCode),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(220, 48),
            foregroundColor: PaletteEsc.bleu,
            side: const BorderSide(color: PaletteEsc.bleu),
          ),
          child: const Text('Changer le code'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed:
              () => _demanderVerification(_ActionApresVerification.desactiver),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(220, 48),
            foregroundColor: PaletteEsc.rouge,
            side: const BorderSide(color: PaletteEsc.rouge),
          ),
          child: const Text('Désactiver'),
        ),
      ],
    );
  }
}
