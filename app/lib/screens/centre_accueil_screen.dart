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
  final void Function(DemandeCentreAccueil demande)? onEnvoyerRegie;
  final DateTime? heureFixe;

  const CentreAccueilScreen({
    super.key,
    this.bureau = false,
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
  int _etape = 0;
  CentreAccueilData? _data;
  bool _chargement = true;
  String? _erreur;
  String _type = 'temoignage';
  String _source = 'main_levee';
  bool _afficherNom = false;
  bool _partagerContact = false;
  bool _envoi = false;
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
  bool get _peutAccueil =>
      ['admin_eglise', 'responsable_culte', 'accueil_culte'].contains(_role);
  bool get _peutValider =>
      ['admin_eglise', 'responsable_culte'].contains(_role);

  Future<void> _ajouter() async {
    if (_nom.text.trim().length < 2 || _envoi) return;
    final etat = context.read<AppState>();
    final clientUuid =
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
      'telephone': _partagerContact && _telephone.text.trim().isNotEmpty
          ? _telephone.text.trim()
          : null,
      'client_uuid': clientUuid,
    };
    setState(() => _envoi = true);
    try {
      await etat.api.creerDemandeCentreAccueil(corps);
      _nom.clear();
      _motif.clear();
      _telephone.clear();
      setState(() {
        _afficherNom = false;
        _partagerContact = false;
      });
      await _charger();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Demande ajoutée à la file.')),
        );
      }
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
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Hors ligne. Demande gardée, envoi automatique.'),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _maj(DemandeCentreAccueil demande, Map<String, dynamic> corps) async {
    final etat = context.read<AppState>();
    try {
      await etat.api.majDemandeCentreAccueil(demande.id, corps);
      await _charger();
    } on ApiException catch (e) {
      if (e.code == 'hors_ligne' && etat.user != null) {
        await FileHorsLigneService().ajouter(
          etat.user!.id,
          typeAction: 'centre_accueil.maj',
          charge: {'id': demande.id, ...corps, 'eglise_id': etat.church?.id},
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Hors ligne. Action gardée, envoi automatique.'),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _creerQr() async {
    try {
      final session = await context
          .read<AppState>()
          .api
          .creerSessionQrCentreAccueil();
      if (mounted) setState(() => _sessionQr = session);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  String get _urlQr {
    final chemin = _sessionQr?.chemin ?? '/?accueil=exemple';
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
          selectedColor: const Color(0xFFD6E8F7),
          backgroundColor: Colors.white,
          side: const BorderSide(color: _bordure),
          labelStyle: const TextStyle(color: _texte, fontWeight: FontWeight.w600),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(backgroundColor: _bleu, foregroundColor: Colors.white),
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
              _entete(data),
              const SizedBox(height: 16),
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
                        onPressed: _charger,
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                )
              else if (data != null) ...[
                _chiffres(data),
                const SizedBox(height: 14),
                _parcours(),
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
          ),
        ),
      ),
        ),
    );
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
                'Centre Accueil culte',
                style: TextStyle(
                  color: _texte,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Une seule file intelligente. Témoignage, nouvelle personne, '
                'prière, assistance. Personne oubliée pendant le culte.',
                style: TextStyle(color: _doux, fontSize: 16, height: 1.35),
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
                'Culte en direct. $heure',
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
      (data.chiffre('en_attente'), 'Demandes en attente de validation', const Color(0xFFB7791F)),
      (data.chiffre('validees'), 'Validées. Prêtes à passer', _bleu),
      (data.chiffre('nouvelles_a_saluer'), 'Nouvelles personnes à saluer', const Color(0xFF0E7C66)),
      (data.chiffre('urgences'), 'Urgences discrètes en cours', const Color(0xFFC0392B)),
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

  Widget _parcours() {
    const etapes = [
      ('Main levée ou QR', 'La personne signale son besoin'),
      ('Accueil saisit', 'Nom, type, accord'),
      ('Responsable valide', 'Ordre et bon moment'),
      ('Régie projette', 'Nom seulement'),
      ('Suivi doux', 'Saluée, puis accompagnée'),
    ];
    const details = [
      'Étape 1. Main levée dans la salle ou QR scanné sur la télévision. '
          'La personne reste à sa place. Aucune file devant la scène.',
      'Étape 2. L’accueil saisit le nom, le type et les accords. '
          'Rien ne part à la télévision sans validation.',
      'Étape 3. Le responsable valide, reporte ou écarte. '
          'Urgence discrète toujours en premier.',
      'Étape 4. La régie reçoit le nom validé seulement. '
          'Jamais le téléphone, jamais le motif privé.',
      'Étape 5. Chaque nouvelle personne est saluée. '
          'Message demain, appel dans trois jours, sans pression.',
    ];
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Parcours d’une demande. Touchez une étape.',
            style: TextStyle(
              color: _texte,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final colonnes = c.maxWidth >= 900 ? 5 : 2;
              final largeur = (c.maxWidth - (colonnes - 1) * 10) / colonnes;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < etapes.length; i++)
                    SizedBox(
                      width: i == 4 && colonnes == 2 ? c.maxWidth : largeur,
                      child: InkWell(
                        key: ValueKey('centre-etape-$i'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _etape = i),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _etape == i
                                ? const Color(0xFFE3EEF9)
                                : const Color(0xFFF4F8FB),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _etape == i ? _bleu : _bordure,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: _bleu,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                etapes[i].$1,
                                style: const TextStyle(
                                  color: _texte,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                etapes[i].$2,
                                style: const TextStyle(color: _doux),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Text(details[_etape], style: const TextStyle(color: _doux)),
        ],
      ),
    );
  }

  Widget _onglets(CentreAccueilData data) {
    final tous = [
      ('Accueil', Icons.person_add_alt_1_rounded, 0),
      ('Responsable', Icons.list_alt_rounded, data.chiffre('en_attente')),
      ('Régie TV', Icons.monitor_rounded, 0),
      ('Après le culte', Icons.check_rounded, 0),
    ];
    final indices = switch (_role) {
      'regie_culte' => const [2],
      'accueil_culte' => const [0, 3],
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
      const SizedBox(height: 4),
      Text(sousTitre, style: const TextStyle(color: _doux, fontSize: 15)),
      const SizedBox(height: 14),
    ],
  );

  Widget _choix(String valeur, String libelle, IconData icone, String actuel,
      ValueChanged<String> onTap) {
    final actif = valeur == actuel;
    return ChoiceChip(
      key: ValueKey('centre-choix-$valeur'),
      selected: actif,
      onSelected: (_) => onTap(valeur),
      avatar: Icon(icone, size: 17, color: actif ? _bleu : _doux),
      label: Text(libelle),
      selectedColor: const Color(0xFFE3EEF9),
      side: BorderSide(color: actif ? _bleu : _bordure),
      labelStyle: TextStyle(
        color: actif ? _bleu : _texte,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _accueil(CentreAccueilData data) {
    final formulaire = _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Nouvelle demande',
            style: TextStyle(
              color: _texte,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Text(
            'Choisissez le type. Écrivez le nom. Ajoutez à la file.',
            style: TextStyle(color: _doux),
          ),
          const SizedBox(height: 16),
          const Text(
            'Type de demande',
            style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _choix('temoignage', 'Témoignage', Icons.mic_rounded, _type,
                  (v) => setState(() => _type = v)),
              _choix('nouvelle_personne', 'Nouvelle personne',
                  Icons.person_add_alt_1_rounded, _type,
                  (v) => setState(() => _type = v)),
              _choix('priere', 'Prière', Icons.favorite_rounded, _type,
                  (v) => setState(() => _type = v)),
              _choix('assistance', 'Assistance', Icons.help_rounded, _type,
                  (v) => setState(() => _type = v)),
              _choix('urgence_discrete', 'Urgence discrète',
                  Icons.warning_amber_rounded, _type,
                  (v) => setState(() => _type = v)),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Nom de la personne',
            style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('centre-nom'),
            controller: _nom,
            decoration: const InputDecoration(
              hintText: 'Exemple. Marie K.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Source de la demande',
            style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _choix('main_levee', 'Main levée', Icons.back_hand_rounded,
                  _source, (v) => setState(() => _source = v)),
              _choix('qr_television', 'QR télévision', Icons.qr_code_rounded,
                  _source, (v) => setState(() => _source = v)),
              _choix('accueil', 'Accueil', Icons.door_front_door_rounded,
                  _source, (v) => setState(() => _source = v)),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Motif court. Visible par le responsable seulement',
            style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('centre-motif'),
            controller: _motif,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Exemple. Guérison reçue cette semaine',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            key: const ValueKey('centre-afficher-nom'),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Afficher le nom à la télévision',
              style: TextStyle(fontWeight: FontWeight.w800, color: _texte),
            ),
            subtitle: const Text(
              'Masqué par défaut. Activé seulement avec accord clair de la personne.',
            ),
            value: _afficherNom,
            onChanged: (_type == 'temoignage' ||
                    _type == 'nouvelle_personne')
                ? (v) => setState(() => _afficherNom = v)
                : null,
          ),
          SwitchListTile(
            key: const ValueKey('centre-partager-contact'),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Partager le contact avec l’accueil',
              style: TextStyle(fontWeight: FontWeight.w800, color: _texte),
            ),
            subtitle: const Text(
              'Pour saluer et suivre après le culte. Jamais montré à la régie.',
            ),
            value: _partagerContact,
            onChanged: (v) => setState(() => _partagerContact = v),
          ),
          if (_partagerContact) ...[
            const Text(
              'Téléphone de la personne',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('centre-telephone'),
              controller: _telephone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                hintText: '07 00 00 00 00',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            key: const ValueKey('centre-ajouter'),
            onPressed: _peutAccueil && !_envoi ? _ajouter : null,
            icon: const Icon(Icons.add_rounded),
            label: Text(_envoi ? 'Ajout en cours' : 'Ajouter à la file'),
            style: FilledButton.styleFrom(
              backgroundColor: _bleu,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ],
      ),
    );
    final qr = _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'QR sur la télévision',
            style: TextStyle(
              color: _texte,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Text(
            'La personne scanne depuis sa place. Elle choisit sa demande sur son téléphone.',
            style: TextStyle(color: _doux),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: _bordure),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: QrImageView(
                  key: const ValueKey('centre-qr-tv'),
                  data: _urlQr,
                  size: 112,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aperçu du code affiché',
                      style: TextStyle(
                        color: _texte,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Témoignage. Nouvelle personne. Prière. Assistance. '
                      'La demande arrive directement dans la file.',
                      style: TextStyle(color: _doux, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(
            key: const ValueKey('centre-creer-qr'),
            style: FilledButton.styleFrom(backgroundColor: _bleu),
            onPressed: _peutAccueil ? _creerQr : null,
            child: Text(
              _sessionQr == null
                  ? 'Créer le QR du culte'
                  : 'Renouveler le QR du culte',
            ),
          ),
          if (_sessionQr != null) ...[
            const SizedBox(height: 8),
            SelectableText(_urlQr, style: const TextStyle(color: _doux)),
          ],
        ],
      ),
    );
    final regles = _carte(
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Règles de confiance',
            style: TextStyle(
              color: _texte,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            'La personne garde le contrôle de ses informations.',
            style: TextStyle(color: _doux),
          ),
          SizedBox(height: 12),
          _Regle('Jamais de projection surprise',
              'Le responsable valide chaque passage avant la télévision.'),
          _Regle('Nom affiché seulement avec accord',
              'Le nom du témoignage reste optionnel. Afficher ou masquer en un toucher.'),
          _Regle('Coordonnées pour l’accueil seulement',
              'La régie reçoit le nom. Jamais le téléphone.'),
          _Regle('Aucun compte sans accord',
              'La nouvelle personne est saluée. Elle choisit la suite.'),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection(
          'Accueil. Saisie rapide',
          'Main levée dans la salle. L’accueil saisit en quelques secondes. '
              'Rien ne part à la télévision sans validation.',
        ),
        LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  formulaire,
                  const SizedBox(height: 14),
                  qr,
                  const SizedBox(height: 14),
                  regles,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: formulaire),
                const SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [qr, const SizedBox(height: 14), regles],
                  ),
                ),
              ],
            );
          },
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
    'en_attente' => d.type == 'urgence_discrete'
        ? 'Priorité discrète · En attente de validation'
        : 'En attente de validation',
    'validee' => 'Validée par le responsable',
    'en_cours' => 'En cours maintenant',
    'terminee' => 'Terminée',
    'reportee' => 'Reportée',
    _ => 'Écartée',
  };

  Widget _responsable(CentreAccueilData data) {
    final demandes = data.demandes
        .where((d) => d.statut != 'terminee' && d.statut != 'ecartee')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection(
          'Responsable. File de validation',
          'Urgence discrète toujours en premier. Validez, puis appelez la personne au bon moment.',
        ),
        for (var i = 0; i < demandes.length; i++) ...[
          _carteDemande(demandes[i], i + 1),
          const SizedBox(height: 12),
        ],
        if (demandes.isEmpty)
          _carte(child: const Text('Aucune demande en cours.')),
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
                            ? 'Nom affiché à la télévision'
                            : 'Nom masqué à la télévision'
                      : 'Jamais projeté à la télévision',
                ),
              ),
              if (d.partagerContact)
                const Chip(label: Text('Contact partagé avec l’accueil')),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (d.statut == 'en_attente' || d.statut == 'reportee')
                FilledButton(
                  key: ValueKey('centre-valider-${d.id}'),
                  onPressed: _peutValider
                      ? () => _maj(d, {'statut': 'validee'})
                      : null,
                  child: const Text('Valider'),
                ),
              if (d.statut == 'validee') ...[
                FilledButton(
                  key: ValueKey('centre-appeler-${d.id}'),
                  onPressed: () => _maj(d, {'statut': 'en_cours'}),
                  child: const Text('Appeler maintenant'),
                ),
                OutlinedButton(
                  onPressed: () => _maj(d, {'monter': true}),
                  child: const Text('Monter dans l’ordre'),
                ),
              ],
              if (d.statut == 'en_cours')
                FilledButton(
                  key: ValueKey('centre-terminer-${d.id}'),
                  onPressed: () => _maj(d, {'statut': 'terminee'}),
                  child: const Text('Terminer ce passage'),
                ),
              if (projetable && d.afficherNomTv)
                OutlinedButton(
                  onPressed: () => _maj(d, {'afficher_nom_tv': false}),
                  child: const Text('Masquer le nom à la TV'),
                ),
              if (d.statut != 'en_cours') ...[
                OutlinedButton(
                  onPressed: () => _maj(d, {'statut': 'reportee'}),
                  child: const Text('Reporter'),
                ),
                TextButton(
                  onPressed: () => _maj(d, {'statut': 'ecartee'}),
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
    final file = data.demandes
        .where(
          (d) =>
              (d.type == 'temoignage' || d.type == 'nouvelle_personne') &&
              (d.statut == 'en_cours' || d.statut == 'validee'),
        )
        .toList();
    final actuelle = file.isEmpty ? null : file.first;
    final suivante = file.length > 1 ? file[1] : null;
    final titre = actuelle?.type == 'nouvelle_personne'
        ? 'Bienvenue'
        : 'Témoignage';
    final sousTitre = actuelle?.type == 'nouvelle_personne'
        ? 'Nous sommes heureux de vous accueillir.'
        : 'Dieu agit encore';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection(
          'Régie. Aperçu télévision',
          'La régie voit le nom seulement. Le programme reste fluide, sans surprise à l’écran.',
        ),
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
                    ? 'Écran neutre. Aucune demande validée.'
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
            'Suivant validé. ${suivante.nom} · ${suivante.libelleType}',
            style: const TextStyle(color: _texte, fontWeight: FontWeight.w700),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (actuelle != null && actuelle.afficherNomTv)
              OutlinedButton(
                onPressed: () => _maj(actuelle, {'afficher_nom_tv': false}),
                child: const Text('Masquer le nom'),
              ),
            if (actuelle != null)
              FilledButton(
                key: const ValueKey('centre-envoyer-regie'),
                onPressed: () {
                  if (widget.onEnvoyerRegie != null) {
                    widget.onEnvoyerRegie!(actuelle);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Nom validé prêt pour la régie. ${actuelle.nom}',
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Envoyer le nom à la régie'),
              ),
            if (actuelle != null)
              FilledButton.tonal(
                onPressed: () => _maj(actuelle, {'statut': 'terminee'}),
                child: const Text('Terminer. Personne suivante'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Assistance et urgence discrète jamais projetées. '
          'L’écran garde un visuel neutre. L’équipe accueil agit en silence dans la salle.',
          style: TextStyle(color: _doux),
        ),
        const SizedBox(height: 16),
        _carte(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ce que voit la régie',
                style: TextStyle(
                  color: _texte,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'Ordre de passage validé. Nom seulement. Aucun téléphone, aucun motif privé.',
                style: TextStyle(color: _doux),
              ),
              const SizedBox(height: 10),
              for (final d in file)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_iconeType(d.type), color: _bleu),
                  title: Text(d.nom),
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
    final nouvelles = data.demandes
        .where((d) => d.type == 'nouvelle_personne' && d.statut != 'ecartee')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreSection(
          'Après le culte. Suivi doux',
          'Chaque nouvelle personne est saluée. Le suivi avance pas à pas, sans pression.',
        ),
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
                      ? 'Contact accueil. ${d.telephone}'
                      : 'Contact non partagé. Saluer sur place seulement.',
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
                      label: const Text('Saluée aujourd’hui'),
                      onSelected: (v) => _maj(d, {'saluee': v}),
                    ),
                    FilterChip(
                      selected: d.messageEnvoye,
                      label: const Text('Message demain'),
                      onSelected: (v) => _maj(d, {'message_envoye': v}),
                    ),
                    FilterChip(
                      selected: d.appelFait,
                      label: const Text('Appel dans trois jours'),
                      onSelected: (v) => _maj(d, {'appel_fait': v}),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Bouton Salué après la rencontre · Mot doux de bienvenue · '
                  'Invitation au prochain culte',
                  style: TextStyle(color: _doux),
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
                'Résumé du culte',
                style: TextStyle(
                  color: _texte,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${data.chiffre('terminees')} demande traitée pendant le culte. '
                '${data.chiffre('temoignages_termines')} témoignage terminé. '
                '${data.chiffre('nouvelles_saluees')} nouvelle personne saluée '
                'sur ${data.chiffre('nouvelles_total')}.',
                style: const TextStyle(color: _doux, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Regle extends StatelessWidget {
  final String titre;
  final String texte;
  const _Regle(this.titre, this.texte);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.check_circle_rounded, color: Color(0xFF0B5CAD)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titre,
                style: const TextStyle(
                  color: Color(0xFF102A43),
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(texte, style: const TextStyle(color: Color(0xFF5B7186))),
            ],
          ),
        ),
      ],
    ),
  );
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
        .catchError((_) {});
  }

  @override
  void dispose() {
    _nom.dispose();
    _motif.dispose();
    _telephone.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    if (_nom.text.trim().length < 2 || _envoi) return;
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.envoyerDemandeCentreAccueilPublic(
        widget.jeton,
        {
          'type': _type,
          'nom': _nom.text.trim(),
          'motif': _motif.text.trim().isEmpty ? null : _motif.text.trim(),
          'afficher_nom_tv':
              _afficherNom &&
              (_type == 'temoignage' || _type == 'nouvelle_personne'),
          'partager_contact': _partagerContact,
          'telephone': _partagerContact && _telephone.text.trim().isNotEmpty
              ? _telephone.text.trim()
              : null,
          'client_uuid':
              'qr-${DateTime.now().microsecondsSinceEpoch}-${_nom.text.hashCode.abs()}',
        },
      );
      if (mounted) setState(() => _recu = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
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
              'Centre Accueil culte',
              style: TextStyle(
                color: Color(0xFF102A43),
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              _eglise.isEmpty
                  ? 'Votre demande arrive directement dans la file.'
                  : '$_eglise. Votre demande arrive directement dans la file.',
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
                        'Demande reçue. L’accueil va vous accompagner.',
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
                        'Votre demande',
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
                              selected: _type == item.$1,
                              label: Text(item.$2),
                              onSelected: (_) =>
                                  setState(() => _type = item.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        key: const ValueKey('centre-public-nom'),
                        controller: _nom,
                        decoration: const InputDecoration(
                          labelText: 'Nom de la personne',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _motif,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Motif court, responsable seulement',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Afficher le nom à la télévision'),
                        subtitle: const Text(
                          'Masqué par défaut, seulement avec votre accord.',
                        ),
                        value: _afficherNom,
                        onChanged:
                            (_type == 'temoignage' ||
                                _type == 'nouvelle_personne')
                            ? (v) => setState(() => _afficherNom = v)
                            : null,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Partager le contact avec l’accueil',
                        ),
                        subtitle: const Text(
                          'Jamais montré à la régie.',
                        ),
                        value: _partagerContact,
                        onChanged: (v) =>
                            setState(() => _partagerContact = v),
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
                      FilledButton(
                        key: const ValueKey('centre-public-envoyer'),
                        onPressed: _envoi ? null : _envoyer,
                        child: const Text('Envoyer ma demande'),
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
