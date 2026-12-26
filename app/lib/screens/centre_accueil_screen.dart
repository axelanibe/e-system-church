import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/centre_accueil.dart';
import '../services/api_service.dart';
import '../services/file_hors_ligne_service.dart';
import '../state/app_state.dart';

/// Centre Accueil culte, copie de la maquette validée par Axel.
/// Une seule file, validation responsable, nom TV optionnel,
/// coordonnées accueil seulement, urgence jamais projetée.
class CentreAccueilScreen extends StatefulWidget {
  final bool bureau;

  /// Intégré interface Culte unique, mode selon compte.
  final bool integre;
  final String mode;
  final void Function(DemandeCentreAccueil demande)? onEnvoyerRegie;
  final DateTime? heureFixe;

  const CentreAccueilScreen({
    super.key,
    this.bureau = false,
    this.integre = false,
    this.mode = '',
    this.onEnvoyerRegie,
    this.heureFixe,
  });

  @override
  State<CentreAccueilScreen> createState() => _CentreAccueilScreenState();
}

class _CentreAccueilScreenState extends State<CentreAccueilScreen> {
  static const _fond = Color(0xFFEEF3F8);
  static const _texte = Color(0xFF102A43);
  static const _doux = Color(0xFF5B7186);
  static const _bleu = Color(0xFF0B5CAD);
  static const _bordure = Color(0xFFD8E2EC);

  int _onglet = 0;
  CentreAccueilData? _data;
  bool _chargement = true;
  String? _erreur;
  String _type = 'temoignage';
  String _source = 'main_levee';
  bool _afficherNom = false;
  bool _partagerContact = false;
  bool _envoi = false;
  bool _qrEnCours = false;
  String? _erreurNom;
  String? _erreurAjout;
  String? _clientUuidEnCours;
  final Set<String> _actionsEnCours = {};
  final List<DemandeCentreAccueil> _enAttenteLocale = [];
  SessionQrCentreAccueil? _sessionQr;
  final _nom = TextEditingController();
  final _motif = TextEditingController();
  final _telephone = TextEditingController();

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _nom.dispose();
    _motif.dispose();
    _telephone.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final data = await context.read<AppState>().api.getCentreAccueil();
      if (!mounted) return;
      setState(() {
        _data = data;
        if (data.role == 'regie_culte') _onglet = 2;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  String get _role => _data?.role ?? context.read<AppState>().role ?? '';
  bool get _peutAccueil => [
    'super_admin',
    'admin_eglise',
    'responsable_culte',
    'accueil_culte',
  ].contains(_role);
  bool get _peutValider =>
      ['super_admin', 'admin_eglise', 'responsable_culte'].contains(_role);

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  bool _actionEnCours(DemandeCentreAccueil d) =>
      _actionsEnCours.any((cle) => cle.startsWith('${d.id}:'));

  Future<bool> _ajouter() async {
    if (_envoi) return false;
    if (_nom.text.trim().length < 2) {
      setState(() {
        _erreurNom = 'Nom requis';
        _erreurAjout = 'Nom requis';
      });
      _message('Nom requis');
      return false;
    }
    final etat = context.read<AppState>();
    // Identifiant stable jusqu'au succès, doublon impossible au rejeu.
    final clientUuid =
        _clientUuidEnCours ??=
        'centre-${DateTime.now().microsecondsSinceEpoch}-${_nom.text.hashCode.abs()}';
    final corps = <String, dynamic>{
      'type': _type,
      'nom': _nom.text.trim(),
      'source': _source,
      'motif': _motif.text.trim().isEmpty ? null : _motif.text.trim(),
      'afficher_nom_tv':
          _afficherNom &&
          (_type == 'temoignage' || _type == 'nouvelle_personne'),
      'partager_contact': _partagerContact,
      'telephone':
          _partagerContact && _telephone.text.trim().isNotEmpty
          ? _telephone.text.trim()
          : null,
      'client_uuid': clientUuid,
    };
    setState(() {
      _envoi = true;
      _erreurNom = null;
      _erreurAjout = null;
    });
    try {
      await etat.api.creerDemandeCentreAccueil(corps);
      _clientUuidEnCours = null;
      _nom.clear();
      _motif.clear();
      _telephone.clear();
      setState(() {
        _afficherNom = false;
        _partagerContact = false;
      });
      await _charger();
      if (mounted) setState(() => _onglet = 1);
      _message('Ajoutée à la file');
      return true;
    } on ApiException catch (e) {
      if (e.code == 'hors_ligne' && etat.user != null) {
        await FileHorsLigneService().ajouter(
          etat.user!.id,
          typeAction: 'centre_accueil.creer',
          charge: {
            ...corps,
            'motif_demande': corps['motif'],
            'eglise_id': etat.church?.id,
          }..remove('motif'),
        );
        _clientUuidEnCours = null;
        setState(() {
          _enAttenteLocale.add(
            DemandeCentreAccueil(
              id: 'locale-$clientUuid',
              type: _type,
              nom: corps['nom'] as String,
              source: _source,
              statut: 'en_attente',
              creeLe: DateTime.now(),
            ),
          );
        });
        _nom.clear();
        _motif.clear();
        _telephone.clear();
        if (mounted) setState(() => _onglet = 1);
        _message('Hors ligne · en file');
        return true;
      } else {
        if (mounted) setState(() => _erreurAjout = e.message);
        _message(e.message);
      }
    } catch (_) {
      if (mounted) setState(() => _erreurAjout = 'Ajout impossible');
      _message('Ajout impossible');
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
    return false;
  }

  Future<void> _maj(
    DemandeCentreAccueil demande,
    Map<String, dynamic> corps, {
    required String succes,
  }) async {
    final cle = '${demande.id}:${corps.keys.join('-')}';
    if (_actionsEnCours.contains(cle) || _actionEnCours(demande)) return;
    final etat = context.read<AppState>();
    setState(() => _actionsEnCours.add(cle));
    try {
      await etat.api.majDemandeCentreAccueil(demande.id, corps);
      await _charger();
      _message(succes);
    } on ApiException catch (e) {
      if (e.code == 'hors_ligne' && etat.user != null) {
        try {
          await FileHorsLigneService().ajouter(
            etat.user!.id,
            typeAction: 'centre_accueil.maj',
            charge: {'id': demande.id, ...corps, 'eglise_id': etat.church?.id},
          );
          _message('Hors ligne. Action gardée, envoi automatique.');
        } catch (_) {
          _message('Hors ligne. Action non gardée, réessayez.');
        }
      } else {
        _message(e.message);
      }
    } catch (_) {
      _message('Action impossible. Réessayez dans un instant.');
    } finally {
      if (mounted) setState(() => _actionsEnCours.remove(cle));
    }
  }

  Future<void> _confirmerEcarter(DemandeCentreAccueil d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
        title: const Text('Écarter cette demande ?'),
        content: Text('${d.nom} sortira de la file.'),
        actions: [
          TextButton(
            key: const ValueKey('centre-ecarter-annuler'),
            onPressed: () => Navigator.pop(dialogue, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('centre-ecarter-confirmer'),
            onPressed: () => Navigator.pop(dialogue, true),
            child: const Text('Écarter'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _maj(d, {'statut': 'ecartee'}, succes: 'Demande écartée.');
    }
  }

  Future<void> _creerQr() async {
    if (_qrEnCours) return;
    setState(() => _qrEnCours = true);
    try {
      final session =
          await context.read<AppState>().api.creerSessionQrCentreAccueil();
      if (mounted) setState(() => _sessionQr = session);
      _message('QR du culte prêt.');
    } on ApiException catch (e) {
      _message(e.message);
    } catch (_) {
      _message('QR impossible. Réessayez dans un instant.');
    } finally {
      if (mounted) setState(() => _qrEnCours = false);
    }
  }

  String get _urlQr {
    final chemin = _sessionQr?.chemin ?? '/app/?accueil=exemple';
    if (kIsWeb) return '${Uri.base.origin}$chemin';
    return 'https://e-system-church-web.onrender.com$chemin';
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: _bleu),
        chipTheme: const ChipThemeData(
          selectedColor: Color(0xFFD6E8F7),
          backgroundColor: Colors.white,
          side: BorderSide(color: _bordure),
          labelStyle: TextStyle(
            color: _texte,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _bleu,
            foregroundColor: Colors.white,
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: _fond,
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: _charger,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                widget.bureau ? 24 : 16,
                18,
                widget.bureau ? 24 : 16,
                28,
              ),
              children: [
                if (!widget.integre) ...[
                _entete(data),
                const SizedBox(height: 16),
                ],
                if (_chargement)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_erreur != null)
                  _carte(
                    child: Column(
                      children: [
                        Text(_erreur!, style: const TextStyle(color: _texte)),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: const ValueKey('centre-reessayer'),
                          onPressed: _charger,
                          child: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  )
                else if (data != null) ...[
                  if (widget.integre)
                    _integre(data)
                  else ...[
                  _chiffres(data),
                  const SizedBox(height: 14),
                  _onglets(data),
                  const SizedBox(height: 18),
                  switch (_onglet) {
                    1 => _responsable(data),
                    2 => _regie(data),
                    3 => _apres(data),
                    _ => _accueil(data),
                  },
                ],
              ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _integre(CentreAccueilData data) {
    final mode =
        widget.mode.isNotEmpty
            ? widget.mode
            : _role == 'regie_culte'
            ? 'regie'
            : _role == 'accueil_culte'
            ? 'accueil'
            : 'responsable';
    return switch (mode) {
      'regie' => _regie(data),
      'accueil' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _accueil(data),
          const SizedBox(height: 12),
          ExpansionTile(
            key: const ValueKey('centre-outils-rares'),
            title: const Text('Après culte'),
            children: [_apres(data)],
          ),
        ],
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _responsable(data),
          const SizedBox(height: 12),
          ExpansionTile(
            key: const ValueKey('centre-outils-rares'),
            title: const Text('Outils rares'),
            children: [
              _accueil(data),
              const SizedBox(height: 12),
              _apres(data),
            ],
          ),
        ],
      ),
    };
  }

  Future<void> _modifier(DemandeCentreAccueil d) async {
    final nom = TextEditingController(text: d.nom);
    final motif = TextEditingController(text: d.motif ?? '');
    final texteTv = TextEditingController(text: d.texteTv ?? '');
    final projetable = d.type == 'temoignage' || d.type == 'nouvelle_personne';
    final valide = await showDialog<bool>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Modifier'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const ValueKey('centre-modif-nom'),
                    controller: nom,
                    decoration: const InputDecoration(labelText: 'Nom'),
                  ),
                  TextField(
                    key: const ValueKey('centre-modif-motif'),
                    controller: motif,
                    decoration: const InputDecoration(
                      labelText: 'Note interne',
                    ),
                  ),
                  if (projetable)
                    TextField(
                      key: const ValueKey('centre-modif-texte-tv'),
                      controller: texteTv,
                      decoration: const InputDecoration(labelText: 'Texte TV'),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogue, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('centre-modif-enregistrer'),
                onPressed: () => Navigator.pop(dialogue, true),
                child: const Text('Enregistrer'),
              ),
            ],
          ),
    );
    if (valide != true || !mounted) return;
    if (nom.text.trim().length < 2) {
      _message('Nom requis');
      return;
    }
    await _maj(d, {
      'nom': nom.text.trim(),
      'motif': motif.text.trim().isEmpty ? null : motif.text.trim(),
      if (projetable)
        'texte_tv': texteTv.text.trim().isEmpty ? null : texteTv.text.trim(),
    }, succes: 'Modifiée. Validation relancée si déjà validée.');
  }

  Widget _entete(CentreAccueilData? data) {
    final maintenant = widget.heureFixe ?? DateTime.now();
    final heure =
        '${maintenant.hour} h ${maintenant.minute.toString().padLeft(2, '0')}';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.start,
      spacing: 16,
      runSpacing: 12,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Centre Accueil',
                style: TextStyle(
                  color: _texte,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: _bordure),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.circle, size: 10, color: Color(0xFFD64545)),
              const SizedBox(width: 8),
              Text(
                'En direct · $heure',
                style: const TextStyle(
                  color: _texte,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _carte({required Widget child, EdgeInsets? padding}) => Container(
    padding: padding ?? const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _bordure),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );

  Widget _chiffres(CentreAccueilData data) {
    final items = [
      (data.chiffre('en_attente'), 'Attente', const Color(0xFFB7791F)),
      (data.chiffre('validees'), 'Validées', _bleu),
      (data.chiffre('nouvelles_a_saluer'), 'À saluer', const Color(0xFF0E7C66)),
      (data.chiffre('urgences'), 'Urgences', const Color(0xFFC0392B)),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final colonnes = c.maxWidth >= 900 ? 4 : 2;
        final largeur = (c.maxWidth - (colonnes - 1) * 12) / colonnes;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in items)
              SizedBox(
                width: largeur,
                child: _carte(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.$1}',
                        style: TextStyle(
                          color: item.$3,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.$2,
                        style: const TextStyle(
                          color: _doux,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _onglets(CentreAccueilData data) {
    final tous = [
      ('Accueil', Icons.person_add_alt_1_rounded, 0),
      ('File', Icons.list_alt_rounded, data.chiffre('en_attente')),
      ('Régie', Icons.monitor_rounded, 0),
      ('Après', Icons.check_rounded, 0),
    ];
    final indices = switch (_role) {
      'regie_culte' => const [2],
      'accueil_culte' => const [0, 1, 3],
      _ => const [0, 1, 2, 3],
    };
    final labels = [for (final i in indices) tous[i]];
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: _bordure),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                key: ValueKey('centre-onglet-${indices[i]}'),
                borderRadius: BorderRadius.circular(99),
                onTap: () => setState(() => _onglet = indices[i]),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: _onglet == indices[i] ? _bleu : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        labels[i].$2,
                        size: 17,
                        color: _onglet == indices[i] ? Colors.white : _doux,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          labels[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _onglet == indices[i] ? Colors.white : _doux,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (labels[i].$3 > 0) ...[
                        const SizedBox(width: 6),
                        CircleAvatar(
                          radius: 10,
                          backgroundColor: const Color(0xFFC0392B),
                          child: Text(
                            '${labels[i].$3}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _titreSection(String titre, String sousTitre) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        titre,
        style: const TextStyle(
          color: _texte,
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 10),
    ],
  );

  Future<void> _ouvrirTiroir() async {
    if (!_peutAccueil) {
      _message('Accueil ou responsable seulement');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder:
          (contexte) => StatefulBuilder(
            builder: (contexte, maj) {
              void choisir(VoidCallback action) {
                setState(action);
                maj(() {});
              }

              Widget grille(List<Widget> enfants, int colonnes) =>
                  LayoutBuilder(
                    builder: (contexte, c) {
                      final largeur =
                          (c.maxWidth - (colonnes - 1) * 8) / colonnes;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final e in enfants)
                            SizedBox(width: largeur, child: e),
                        ],
                      );
                    },
                  );
              Widget choixPlein(
                String valeur,
                String libelle,
                IconData icone,
                String actuel,
                ValueChanged<String> onTap,
              ) {
                final actif = valeur == actuel;
                return OutlinedButton.icon(
                  key: ValueKey('centre-choix-$valeur'),
                  onPressed: () => choisir(() => onTap(valeur)),
                  icon: Icon(icone, size: 17),
                  label: Text(
                    libelle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: actif ? _bleu : _texte,
                    backgroundColor:
                        actif ? const Color(0xFFE3EEF9) : Colors.white,
                    side: BorderSide(color: actif ? _bleu : _bordure),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                );
              }

              final projetable =
                  _type == 'temoignage' || _type == 'nouvelle_personne';
              return SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    16 + MediaQuery.of(contexte).viewInsets.bottom,
                  ),
                  child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Nouvelle demande',
            style: TextStyle(
              color: _texte,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
                        const SizedBox(height: 12),
                        grille([
                          choixPlein(
                'temoignage',
                'Témoignage',
                Icons.mic_rounded,
                _type,
                            (v) => _type = v,
              ),
                          choixPlein(
                'nouvelle_personne',
                            'Nouvelle',
                Icons.person_add_alt_1_rounded,
                _type,
                            (v) => _type = v,
              ),
                          choixPlein(
                'priere',
                'Prière',
                Icons.favorite_rounded,
                _type,
                            (v) => _type = v,
              ),
                          choixPlein(
                'assistance',
                'Assistance',
                Icons.help_rounded,
                _type,
                            (v) => _type = v,
              ),
                          choixPlein(
                'urgence_discrete',
                            'Urgence',
                Icons.warning_amber_rounded,
                _type,
                            (v) => _type = v,
          ),
                        ], 2),
                        const SizedBox(height: 12),
          TextField(
            key: const ValueKey('centre-nom'),
            controller: _nom,
                          autofocus: true,
            onChanged: (_) {
                            if (_erreurNom != null || _erreurAjout != null) {
                              choisir(() {
                                _erreurNom = null;
                                _erreurAjout = null;
                              });
                            }
            },
            decoration: InputDecoration(
                            labelText: 'Nom',
              border: const OutlineInputBorder(),
              errorText: _erreurNom,
            ),
          ),
                        const SizedBox(height: 10),
                        grille([
                          choixPlein(
                'main_levee',
                'Main levée',
                Icons.back_hand_rounded,
                _source,
                            (v) => _source = v,
              ),
                          choixPlein(
                'qr_television',
                            'QR TV',
                Icons.qr_code_rounded,
                _source,
                            (v) => _source = v,
              ),
                          choixPlein(
                'accueil',
                'Accueil',
                Icons.door_front_door_rounded,
                _source,
                            (v) => _source = v,
          ),
                        ], 3),
                        const SizedBox(height: 10),
          TextField(
            key: const ValueKey('centre-motif'),
            controller: _motif,
            decoration: const InputDecoration(
                            labelText: 'Motif',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            key: const ValueKey('centre-afficher-nom'),
            contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Nom TV'),
                          value: projetable && _afficherNom,
                          onChanged:
                              projetable
                                  ? (v) => choisir(() => _afficherNom = v)
                : null,
          ),
          SwitchListTile(
            key: const ValueKey('centre-partager-contact'),
            contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Contact accueil'),
            value: _partagerContact,
                          onChanged: (v) => choisir(() => _partagerContact = v),
          ),
          if (_partagerContact) ...[
            TextField(
              key: const ValueKey('centre-telephone'),
              controller: _telephone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                              labelText: 'Téléphone',
                border: OutlineInputBorder(),
              ),
            ),
                          const SizedBox(height: 10),
                        ],
                        if (_erreurAjout != null) ...[
                          Text(
                            _erreurAjout!,
                            key: const ValueKey('centre-erreur-ajout'),
                            style: const TextStyle(
                              color: Color(0xFFB3261E),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
          ],
          FilledButton.icon(
            key: const ValueKey('centre-ajouter'),
                          onPressed:
                              _envoi
                                  ? null
                                  : () async {
                                    maj(() {});
                                    final ok = await _ajouter();
                                    if (!contexte.mounted) return;
                                    if (ok) {
                                      Navigator.of(contexte).pop();
                                    } else {
                                      maj(() {});
                                    }
                                  },
                          icon:
                              _envoi
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.add_rounded),
                          label: Text(_envoi ? 'Ajout…' : 'Ajouter à la file'),
            ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
    );
  }

  Widget _accueil(CentreAccueilData data) {
    final file =
        data.demandes
            .where((d) => d.statut != 'terminee' && d.statut != 'ecartee')
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('centre-nouvelle-demande'),
          onPressed: _peutAccueil ? _ouvrirTiroir : null,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nouvelle demande'),
          ),
          if (!_peutAccueil) ...[
            const SizedBox(height: 8),
            const Text(
            'Accueil ou responsable seulement',
            style: TextStyle(color: _doux, fontWeight: FontWeight.w700),
              ),
          ],
        const SizedBox(height: 14),
        _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'File',
            style: TextStyle(
              color: _texte,
                        fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          ),
                  Text(
                    '${file.length + _enAttenteLocale.length}',
                    style: const TextStyle(
                      color: _bleu,
                      fontWeight: FontWeight.w800,
                ),
                ),
                ],
              ),
              const SizedBox(height: 8),
              if (file.isEmpty && _enAttenteLocale.isEmpty)
                const Text('Aucune demande', style: TextStyle(color: _doux)),
              for (final d in [..._enAttenteLocale, ...file].take(6))
                ListTile(
                  key: ValueKey('centre-file-${d.id}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_iconeType(d.type), color: _bleu),
                  title: Text(
                    d.nom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${d.libelleType} · ${_statutLibelle(d)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    key: ValueKey('centre-file-voir-${d.id}'),
                    tooltip: 'Voir',
                    onPressed: () => setState(() => _onglet = 1),
                    icon: const Icon(Icons.list_alt_rounded),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _carte(
                child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              const Text(
                'QR TV',
                      style: TextStyle(
                        color: _texte,
                  fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
              const SizedBox(height: 12),
              Center(
                child: QrImageView(
                  key: const ValueKey('centre-qr-tv'),
                  data: _urlQr,
                  size: 132,
              ),
          ),
              const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('centre-creer-qr'),
            onPressed: _peutAccueil && !_qrEnCours ? _creerQr : null,
                icon:
                    _qrEnCours
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.qr_code_rounded),
            label: Text(
              _qrEnCours
                      ? 'QR…'
                  : _sessionQr == null
                      ? 'Créer QR'
                      : 'Nouveau QR',
          ),
            ),
          if (_sessionQr != null) ...[
            const SizedBox(height: 8),
            SelectableText(_urlQr, style: const TextStyle(color: _doux)),
          ],
        ],
      ),
        ),
      ],
    );
  }

  IconData _iconeType(String type) => switch (type) {
    'temoignage' => Icons.mic_rounded,
    'nouvelle_personne' => Icons.person_add_alt_1_rounded,
    'priere' => Icons.favorite_rounded,
    'assistance' => Icons.help_rounded,
    _ => Icons.warning_amber_rounded,
  };

  Color _couleurType(String type) => switch (type) {
    'temoignage' => _bleu,
    'nouvelle_personne' => const Color(0xFF0E7C66),
    'priere' => const Color(0xFF0B5CAD),
    'assistance' => const Color(0xFFB7791F),
    _ => const Color(0xFFC0392B),
  };

  String _statutLibelle(DemandeCentreAccueil d) => switch (d.statut) {
    'en_attente' =>
      d.type == 'urgence_discrete' ? 'Urgence · Attente' : 'Attente',
    'validee' => 'Validée',
    'en_cours' => 'En cours',
    'terminee' => 'Terminée',
    'reportee' => 'Reportée',
    _ => 'Écartée',
  };

  Widget _iconeAction(DemandeCentreAccueil d, IconData icone) =>
      _actionEnCours(d)
      ? const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : Icon(icone, size: 18);

  Widget _responsable(CentreAccueilData data) {
    final demandes = [
      ..._enAttenteLocale,
      ...data.demandes.where(
        (d) => d.statut != 'terminee' && d.statut != 'ecartee',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection('File', ''),
        if (!_peutValider) ...[
          const Text(
            'Lecture seule',
            style: TextStyle(color: _doux, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < demandes.length; i++) ...[
          _carteDemande(demandes[i], i + 1),
          const SizedBox(height: 12),
        ],
        if (demandes.isEmpty) _carte(child: const Text('Aucune demande')),
      ],
    );
  }

  Widget _carteDemande(DemandeCentreAccueil d, int rang) {
    final projetable = d.type == 'temoignage' || d.type == 'nouvelle_personne';
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$rang',
                style: const TextStyle(
                  color: _doux,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 12),
              CircleAvatar(
                backgroundColor: _couleurType(d.type).withValues(alpha: 0.12),
                child: Icon(_iconeType(d.type), color: _couleurType(d.type)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.nom,
                      style: const TextStyle(
                        color: _texte,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${d.libelleType} · ${d.libelleSource} · ${d.heure}',
                      style: const TextStyle(color: _doux),
                    ),
                    if (d.motif != null && d.motif!.isNotEmpty)
                      Text(d.motif!, style: const TextStyle(color: _texte)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(label: Text(_statutLibelle(d))),
              Chip(
                label: Text(
                  projetable
                      ? d.afficherNomTv
                          ? 'Nom TV'
                          : 'Nom masqué'
                      : 'Hors TV',
                ),
              ),
              if (d.partagerContact) const Chip(label: Text('Contact accueil')),
              if (d.assigneNom != null)
                Chip(label: Text('Assigné · ${d.assigneNom}')),
              if (d.valideParNom != null)
                Chip(label: Text('Validée par ${d.valideParNom}')),
              if (d.texteTv != null && d.texteTv!.isNotEmpty)
                Chip(label: Text('TV · ${d.texteTv}')),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (d.statut == 'en_attente' || d.statut == 'reportee')
                FilledButton.icon(
                  key: ValueKey('centre-valider-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _maj(d, {
                          'statut': 'validee',
                        }, succes: 'Demande validée.')
                      : null,
                  icon: _iconeAction(d, Icons.check_rounded),
                  label: Text(_actionEnCours(d) ? 'En cours' : 'Valider'),
                ),
              if (d.statut == 'validee') ...[
                FilledButton.icon(
                  key: ValueKey('centre-appeler-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _maj(d, {
                          'statut': 'en_cours',
                        }, succes: 'Personne appelée.')
                      : null,
                  icon: _iconeAction(d, Icons.campaign_rounded),
                  label: Text(_actionEnCours(d) ? 'En cours' : 'Appeler'),
                ),
                OutlinedButton(
                  key: ValueKey('centre-monter-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _maj(d, {
                          'monter': true,
                        }, succes: 'Ordre de passage mis à jour.')
                      : null,
                  child: const Text('Monter'),
                ),
              ],
              if (d.statut == 'en_cours')
                FilledButton.icon(
                  key: ValueKey('centre-terminer-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _maj(d, {
                          'statut': 'terminee',
                        }, succes: 'Passage terminé.')
                      : null,
                  icon: _iconeAction(d, Icons.done_all_rounded),
                  label: Text(_actionEnCours(d) ? 'En cours' : 'Terminer'),
                ),
              if (projetable && d.afficherNomTv)
                OutlinedButton(
                  key: ValueKey('centre-masquer-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _maj(d, {
                          'afficher_nom_tv': false,
                        }, succes: 'Nom masqué à la télévision.')
                      : null,
                  child: const Text('Masquer nom'),
                ),
              OutlinedButton(
                key: ValueKey('centre-modifier-${d.id}'),
                onPressed:
                    _peutValider && !_actionEnCours(d)
                        ? () => _modifier(d)
                        : null,
                child: const Text('Modifier'),
              ),
              OutlinedButton(
                key: ValueKey('centre-assigner-${d.id}'),
                onPressed:
                    _peutValider && !_actionEnCours(d)
                        ? () {
                          final moi = context.read<AppState>().user?.id;
                          if (moi == null) {
                            _message('Compte requis');
                            return;
                          }
                          _maj(
                            d,
                            {'assigne_a': d.assigneA == moi ? null : moi},
                            succes:
                                d.assigneA == moi
                                    ? 'Assignation retirée.'
                                    : 'Assignée à vous.',
                          );
                        }
                        : null,
                child: Text(
                  d.assigneA != null &&
                          d.assigneA == context.read<AppState>().user?.id
                      ? 'Désassigner'
                      : "M'assigner",
                ),
              ),
              if (d.statut != 'en_cours') ...[
                OutlinedButton(
                  key: ValueKey('centre-reporter-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _maj(d, {
                          'statut': 'reportee',
                        }, succes: 'Demande reportée.')
                      : null,
                  child: const Text('Reporter'),
                ),
                TextButton(
                  key: ValueKey('centre-ecarter-${d.id}'),
                  onPressed:
                      _peutValider && !_actionEnCours(d)
                      ? () => _confirmerEcarter(d)
                      : null,
                  child: const Text('Écarter'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _regie(CentreAccueilData data) {
    final file =
        data.demandes
        .where(
          (d) =>
              (d.type == 'temoignage' || d.type == 'nouvelle_personne') &&
              (d.statut == 'en_cours' || d.statut == 'validee'),
        )
        .toList();
    final actuelle = file.isEmpty ? null : file.first;
    final suivante = file.length > 1 ? file[1] : null;
    final titre =
        actuelle?.type == 'nouvelle_personne' ? 'Bienvenue' : 'Témoignage';
    final sousTitre =
        (actuelle?.texteTv != null && actuelle!.texteTv!.isNotEmpty)
            ? actuelle.texteTv!
            : actuelle?.type == 'nouvelle_personne'
        ? 'Nous sommes heureux de vous accueillir.'
        : 'Dieu agit encore';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection('Régie TV', ''),
        Container(
          key: const ValueKey('centre-apercu-tv'),
          constraints: const BoxConstraints(minHeight: 360),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF07162E), Color(0xFF0B3B6E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                titre,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 46,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                sousTitre,
                style: const TextStyle(color: Color(0xFFCFE3F5), fontSize: 20),
              ),
              if (actuelle != null && actuelle.afficherNomTv) ...[
                const SizedBox(height: 18),
                Text(
                  actuelle.nom,
                  key: const ValueKey('centre-nom-tv'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                actuelle == null
                    ? 'Prête'
                    : actuelle.type == 'nouvelle_personne'
                    ? 'Bienvenue parmi nous.'
                    : 'Écoutons ce que Dieu a fait.',
                style: const TextStyle(color: Color(0xFFCFE3F5)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (suivante != null)
          Text(
            suivante.afficherNomTv
                ? 'Suivant · ${suivante.nom} · ${suivante.libelleType}'
                : 'Suivant · ${suivante.libelleType}',
            style: const TextStyle(color: _texte, fontWeight: FontWeight.w700),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (actuelle != null && actuelle.afficherNomTv)
              OutlinedButton(
                key: const ValueKey('centre-regie-masquer'),
                onPressed:
                    _actionEnCours(actuelle)
                    ? null
                    : () => _maj(actuelle, {
                        'afficher_nom_tv': false,
                      }, succes: 'Nom masqué à la télévision.'),
                child: const Text('Masquer nom'),
              ),
            if (actuelle != null)
              FilledButton.icon(
                key: const ValueKey('centre-envoyer-regie'),
                onPressed:
                    _actionEnCours(actuelle)
                    ? null
                    : () async {
                        if (widget.onEnvoyerRegie != null) {
                          widget.onEnvoyerRegie!(actuelle);
                          _message('Nom envoyé à la régie.');
                        } else if (actuelle.statut == 'validee') {
                          await _maj(actuelle, {
                            'statut': 'en_cours',
                          }, succes: 'Nom envoyé à la régie.');
                        } else {
                          _message('Nom déjà à la régie.');
                        }
                      },
                icon: _iconeAction(actuelle, Icons.monitor_rounded),
                label: Text(
                  _actionEnCours(actuelle) ? 'Envoi…' : 'Envoyer régie',
                ),
              ),
            if (actuelle != null)
              FilledButton.tonal(
                key: const ValueKey('centre-regie-terminer'),
                onPressed:
                    _actionEnCours(actuelle)
                    ? null
                    : () => _maj(actuelle, {
                        'statut': 'terminee',
                      }, succes: 'Passage terminé.'),
                child: const Text('Terminer'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _carte(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'File régie',
                style: TextStyle(
                  color: _texte,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              for (final d in file)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_iconeType(d.type), color: _bleu),
                  title: Text(d.afficherNomTv ? d.nom : d.libelleType),
                  subtitle: Text(
                    '${d.libelleType} · ${d.statut == 'en_cours' ? 'En cours' : 'Validée'}',
                  ),
                ),
              if (file.isEmpty) const Text('Aucune demande validée.'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _apres(CentreAccueilData data) {
    final nouvelles =
        data.demandes
            .where(
              (d) => d.type == 'nouvelle_personne' && d.statut != 'ecartee',
            )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection('Après culte', ''),
        for (final d in nouvelles) ...[
          _carte(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  d.nom,
                  style: const TextStyle(
                    color: _texte,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${d.libelleType} · ${d.libelleSource} · ${d.heure}',
                  style: const TextStyle(color: _doux),
                ),
                if (d.motif != null) Text(d.motif!),
                const SizedBox(height: 8),
                Text(
                  d.partagerContact && d.telephone != null
                      ? 'Contact · ${d.telephone}'
                      : 'Contact non partagé',
                  style: const TextStyle(color: _texte),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      key: ValueKey('centre-saluee-${d.id}'),
                      selected: d.saluee,
                      label: const Text('Saluée'),
                      onSelected:
                          _actionEnCours(d)
                          ? null
                          : (v) => _maj(d, {
                              'saluee': v,
                            }, succes: 'Suivi mis à jour.'),
                    ),
                    FilterChip(
                      key: ValueKey('centre-message-${d.id}'),
                      selected: d.messageEnvoye,
                      label: const Text('Message'),
                      onSelected:
                          _actionEnCours(d)
                          ? null
                          : (v) => _maj(d, {
                              'message_envoye': v,
                            }, succes: 'Suivi mis à jour.'),
                    ),
                    FilterChip(
                      key: ValueKey('centre-appel-${d.id}'),
                      selected: d.appelFait,
                      label: const Text('Appel'),
                      onSelected:
                          _actionEnCours(d)
                          ? null
                          : (v) => _maj(d, {
                              'appel_fait': v,
                            }, succes: 'Suivi mis à jour.'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        _carte(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Résumé',
                style: TextStyle(
                  color: _texte,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${data.chiffre('terminees')} terminées · '
                '${data.chiffre('nouvelles_saluees')}/${data.chiffre('nouvelles_total')} saluées',
                style: const TextStyle(color: _doux),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Formulaire public ouvert par le QR télévision, sans compte.
class CentreAccueilPublicScreen extends StatefulWidget {
  final String jeton;
  const CentreAccueilPublicScreen({super.key, required this.jeton});

  @override
  State<CentreAccueilPublicScreen> createState() =>
      _CentreAccueilPublicScreenState();
}

class _CentreAccueilPublicScreenState extends State<CentreAccueilPublicScreen> {
  String _type = 'temoignage';
  bool _afficherNom = false;
  bool _partagerContact = false;
  bool _envoi = false;
  bool _recu = false;
  String? _erreurNom;
  String? _clientUuidEnCours;
  String _eglise = '';
  final _nom = TextEditingController();
  final _motif = TextEditingController();
  final _telephone = TextEditingController();

  @override
  void initState() {
    super.initState();
    context
        .read<AppState>()
        .api
        .egliseCentreAccueilPublic(widget.jeton)
        .then((v) {
          if (mounted) setState(() => _eglise = v);
        })
        .catchError((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Code expiré ou invalide.')),
            );
          }
        });
  }

  @override
  void dispose() {
    _nom.dispose();
    _motif.dispose();
    _telephone.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    if (_envoi) return;
    if (_nom.text.trim().length < 2) {
      setState(() => _erreurNom = 'Écrivez votre nom.');
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Écrivez votre nom.')));
      return;
    }
    setState(() {
      _envoi = true;
      _erreurNom = null;
    });
    final clientUuid =
        _clientUuidEnCours ??=
        'qr-${DateTime.now().microsecondsSinceEpoch}-${_nom.text.hashCode.abs()}';
    try {
      await context
          .read<AppState>()
          .api
          .envoyerDemandeCentreAccueilPublic(widget.jeton, {
          'type': _type,
          'nom': _nom.text.trim(),
          'motif': _motif.text.trim().isEmpty ? null : _motif.text.trim(),
          'afficher_nom_tv':
              _afficherNom &&
              (_type == 'temoignage' || _type == 'nouvelle_personne'),
          'partager_contact': _partagerContact,
            'telephone':
                _partagerContact && _telephone.text.trim().isNotEmpty
              ? _telephone.text.trim()
              : null,
          'client_uuid': clientUuid,
          });
      _clientUuidEnCours = null;
      if (mounted) setState(() => _recu = true);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Envoi impossible. Réessayez dans un instant.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F8),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Centre Accueil',
              style: TextStyle(
                color: Color(0xFF102A43),
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (_eglise.isNotEmpty)
            Text(
                _eglise,
              style: const TextStyle(color: Color(0xFF5B7186), fontSize: 16),
            ),
            const SizedBox(height: 18),
            if (_recu)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF0E7C66),
                        size: 52,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Demande reçue',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Demande',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final item in const [
                            ('temoignage', 'Témoignage'),
                            ('nouvelle_personne', 'Nouvelle personne'),
                            ('priere', 'Prière'),
                            ('assistance', 'Assistance'),
                            ('urgence_discrete', 'Urgence discrète'),
                          ])
                            ChoiceChip(
                              key: ValueKey('centre-public-choix-${item.$1}'),
                              selected: _type == item.$1,
                              label: Text(item.$2),
                              onSelected:
                                  (_) => setState(() => _type = item.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        key: const ValueKey('centre-public-nom'),
                        controller: _nom,
                        onChanged: (_) {
                          if (_erreurNom != null) {
                            setState(() => _erreurNom = null);
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'Nom',
                          border: const OutlineInputBorder(),
                          errorText: _erreurNom,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _motif,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Motif',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      SwitchListTile(
                        key: const ValueKey('centre-public-afficher-nom'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Nom TV'),
                        value: _afficherNom,
                        onChanged:
                            (_type == 'temoignage' ||
                                _type == 'nouvelle_personne')
                            ? (v) => setState(() => _afficherNom = v)
                            : null,
                      ),
                      SwitchListTile(
                        key: const ValueKey('centre-public-partager-contact'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Contact accueil'),
                        value: _partagerContact,
                        onChanged: (v) => setState(() => _partagerContact = v),
                      ),
                      if (_partagerContact)
                        TextField(
                          controller: _telephone,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Téléphone',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const ValueKey('centre-public-envoyer'),
                        onPressed: _envoi ? null : _envoyer,
                        icon:
                            _envoi
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(_envoi ? 'Envoi…' : 'Envoyer'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
