import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/fidele.dart';
import '../models/profil.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Prendre rendez-vous (tranche P4) : demande auprès du pasteur de
/// son église. Date souhaitée, créneau à compléter, motif. Nom du
/// pasteur affiché quand la présentation de l'église le fournit,
/// sinon le libellé seul, aucun nom inventé ; les créneaux du pasteur
/// s'afficheront ici quand ils seront définis.
class RendezVousScreen extends StatefulWidget {
  const RendezVousScreen({super.key});

  @override
  State<RendezVousScreen> createState() => _RendezVousScreenState();
}

class _RendezVousScreenState extends State<RendezVousScreen> {
  final _motifController = TextEditingController();
  DateTime? _date;
  var _envoi = false;
  var _envoye = false;

  /// Formulaire replié par défaut. La liste reste première, le
  /// bouton Nouveau rendez-vous ouvre le formulaire compact.
  var _formulaireOuvert = false;
  late Future<List<CreneauPasteur>> _creneauxFuture;
  late Future<List<RendezVous>> _mesRendezVousFuture;
  Future<ProfilEglise>? _presentationFuture;
  String? _periodeChoisie;
  String? _creneauChoisi;

  @override
  void initState() {
    super.initState();
    _creneauxFuture = context.read<AppState>().api.getMesCreneaux();
    _mesRendezVousFuture = context.read<AppState>().api.getMesRendezVous();
    // Nom du pasteur : présentation publique de mon église
    // (pasteur_principal). Sans église, le libellé seul s'affiche.
    final code = context.read<AppState>().church?.code;
    _presentationFuture = code == null
        ? null
        : context.read<AppState>().api.getPresentation(code);
  }

  @override
  void dispose() {
    _motifController.dispose();
    super.dispose();
  }

  Future<void> _choisirDate() async {
    final maintenant = DateTime.now();
    final choisie = await showDatePicker(
      context: context,
      initialDate: _date ?? maintenant,
      firstDate: DateTime(maintenant.year, maintenant.month, maintenant.day),
      lastDate: DateTime(maintenant.year + 1, maintenant.month, maintenant.day),
    );
    if (choisie != null) setState(() => _date = choisie);
  }

  String get _dateTexte {
    if (_date == null) return 'Choisir une date';
    return formatDateSeule(_date);
  }

  Future<void> _demander() async {
    final appState = context.read<AppState>();

    if (_date == null) {
      if (!mounted) return;
      showApiError(context, 'Choisissez une date souhaitée.');
      return;
    }

    final creneaux = await _creneauxFuture;

    if (creneaux.where((c) => c.actif).isNotEmpty && _creneauChoisi == null) {
      if (!mounted) return;
      showApiError(context, 'Choisissez un créneau proposé par votre église.');
      return;
    }

    final motif = _motifController.text.trim();
    if (motif.length < 2) {
      if (!mounted) return;
      showApiError(context, 'Écrivez le motif de votre rendez-vous.');
      return;
    }

    setState(() => _envoi = true);

    try {
      final date = _date!;
      final iso =
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

      await appState.api.demanderRendezVous(
        dateSouhaitee: iso,
        creneau: _creneauChoisi,
        motif: motif,
      );

      if (!mounted) return;
      setState(() {
        _envoye = true;
        _formulaireOuvert = false;
        _mesRendezVousFuture = context.read<AppState>().api.getMesRendezVous();
      });
    } catch (e) {
      if (!mounted) return;
      showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  void _nouvelleDemande() {
    setState(() {
      _envoye = false;
      _formulaireOuvert = true;
      _date = null;
      _periodeChoisie = null;
      _creneauChoisi = null;
      _motifController.clear();
    });
  }

  /// Créneaux du pasteur (E-RV1) : rien tant qu'il n'a rien défini,
  /// sinon puces de période puis libellés de la période choisie.
  Widget _creneaux() {
    return FutureBuilder<List<CreneauPasteur>>(
      future: _creneauxFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        final creneaux = snapshot.data ?? const <CreneauPasteur>[];
        if (creneaux.isEmpty) {
          return const EtatVideEsc(message: 'Aucun créneau défini.');
        }
        const periodes = {
          'matin': 'Matin',
          'apres-midi': 'Après-midi',
          'soir': 'Soir',
        };
        final presentes = [
          for (final p in periodes.keys)
            if (creneaux.any((c) => c.periode == p)) p,
        ];
        final periode = _periodeChoisie ?? presentes.first;
        final libelles = [
          for (final c in creneaux.where((c) => c.periode == periode))
            c.libelle,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final p in presentes)
                  ChoiceChip(
                    label: Text(periodes[p]!),
                    selected: periode == p,
                    selectedColor: PaletteEsc.bleu,
                    backgroundColor: PaletteEsc.blanc,
                    checkmarkColor: PaletteEsc.blanc,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: periode == p ? PaletteEsc.blanc : PaletteEsc.texte,
                    ),
                    side: BorderSide(
                      color: periode == p
                          ? PaletteEsc.bleu
                          : PaletteEsc.bordure,
                    ),
                    onSelected: (_) => setState(() {
                      _periodeChoisie = p;
                      _creneauChoisi = null;
                    }),
                  ),
              ],
            ),
            if (libelles.any((l) => l != periodes[periode])) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final libelle in libelles.where(
                    (l) => l != periodes[periode],
                  ))
                    ChoiceChip(
                      label: Text(libelle),
                      selected: _creneauChoisi == libelle,
                      selectedColor: PaletteEsc.bleu,
                      backgroundColor: PaletteEsc.blanc,
                      checkmarkColor: PaletteEsc.blanc,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _creneauChoisi == libelle
                            ? PaletteEsc.blanc
                            : PaletteEsc.texte,
                      ),
                      side: BorderSide(
                        color: _creneauChoisi == libelle
                            ? PaletteEsc.bleu
                            : PaletteEsc.bordure,
                      ),
                      onSelected: (_) => setState(() {
                        _creneauChoisi = _creneauChoisi == libelle
                            ? null
                            : libelle;
                      }),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  String _libelleStatut(String statut) => switch (statut) {
    'confirme' => 'Confirmé',
    'refuse' => 'Refusé',
    'annule' => 'Annulé',
    _ => 'En attente',
  };

  Widget _mesRendezVous() {
    return FutureBuilder<List<RendezVous>>(
      future: _mesRendezVousFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return const EtatVideEsc(
            message: 'Rendez-vous illisibles. Réessayez.',
          );
        }
        final rendezVous = snapshot.data ?? const <RendezVous>[];
        if (rendezVous.isEmpty) {
          return const EtatVideEsc(message: 'Aucun rendez-vous');
        }
        return Column(
          children: [
            for (var i = 0; i < rendezVous.length; i++)
              LignePlateEsc(
                icone: 'calendar-check',
                titre: rendezVous[i].motif.isEmpty
                    ? 'Rendez-vous'
                    : rendezVous[i].motif,
                sousTitre: [
                  formatDateSeule(rendezVous[i].date),
                  if ((rendezVous[i].creneau ?? '').isNotEmpty)
                    rendezVous[i].creneau!,
                  _libelleStatut(rendezVous[i].statut),
                ].join(' · '),
                separateur: i < rendezVous.length - 1,
              ),
          ],
        );
      },
    );
  }

  /// Formulaire compact, un seul bloc. Pasteur, date, créneau et
  /// motif regroupés, aucun titre répété.
  Widget _formulaire() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaletteEsc.ligne),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: PaletteEsc.bleuPale,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: IconeLucide(
                    nom: 'user',
                    taille: 18,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FutureBuilder<ProfilEglise>(
                  future: _presentationFuture,
                  builder: (context, snapshot) {
                    final nom = snapshot.data?.pasteurPrincipal;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nom ?? 'Pasteur de mon église',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        if (nom != null)
                          const Text(
                            'Pasteur de mon église',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              IconButton(
                tooltip: 'Fermer le formulaire',
                visualDensity: VisualDensity.compact,
                onPressed: _envoi
                    ? null
                    : () => setState(() => _formulaireOuvert = false),
                icon: const Icon(Icons.close, size: 20),
                color: PaletteEsc.texteSecondaire,
              ),
            ],
          ),
          const SizedBox(height: 10),
          BoutonSmartFidele(
            icone: 'calendar-days',
            label: _dateTexte,
            style: BoutonSmartStyle.secondaire,
            onPressed: _choisirDate,
          ),
          const SizedBox(height: 10),
          _creneaux(),
          const SizedBox(height: 10),
          TextField(
            controller: _motifController,
            style: const TextStyle(fontSize: 16),
            decoration: const InputDecoration(
              labelText: 'Motif *',
              hintText: 'Écrivez votre motif',
            ),
            minLines: 1,
            maxLines: 2,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Rendez-vous')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitreListeEsc(titre: 'Mes rendez-vous'),
            const SizedBox(height: 4),
            _mesRendezVous(),
            const SizedBox(height: 12),
            if (_envoye) ...[
              BlocGrisEsc(
                enfant: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        IconeLucide(
                          nom: 'check-circle-2',
                          couleur: PaletteEsc.bleu,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Demande envoyée à votre pasteur',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    BoutonSmartFidele(
                      label: 'Faire une autre demande',
                      style: BoutonSmartStyle.secondaire,
                      onPressed: _nouvelleDemande,
                    ),
                  ],
                ),
              ),
            ] else if (_formulaireOuvert) ...[
              _formulaire(),
            ] else ...[
              BoutonSmartFidele(
                icone: 'plus',
                label: 'Nouveau rendez-vous',
                onPressed: () => setState(() => _formulaireOuvert = true),
              ),
            ],
          ],
        ),
      ),
      // Envoyer seulement quand le formulaire est ouvert.
      bottomNavigationBar: _formulaireOuvert && !_envoye
          ? BoutonPrincipalBas(
              label: _envoi ? 'Envoi…' : 'Envoyer la demande',
              onPressed: _envoi ? null : _demander,
            )
          : null,
    );
  }
}
