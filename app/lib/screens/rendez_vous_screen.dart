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
    _presentationFuture =
        code == null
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
                    selectedColor: PaletteEsc.boutonSecondaire,
                    backgroundColor: PaletteEsc.surface,
                    side: BorderSide.none,
                    onSelected:
                        (_) => setState(() {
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
                      selectedColor: PaletteEsc.boutonSecondaire,
                      backgroundColor: PaletteEsc.surface,
                      side: BorderSide.none,
                      onSelected:
                          (_) => setState(() {
                            _creneauChoisi =
                                _creneauChoisi == libelle ? null : libelle;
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
                titre:
                    rendezVous[i].motif.isEmpty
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Rendez-vous')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitreListeEsc(titre: 'Mes rendez-vous'),
            const SizedBox(height: 8),
            _mesRendezVous(),
            const TitreSectionEsc(titre: 'Nouveau rendez-vous'),
            if (_envoye) ...[
              const SizedBox(height: 16),
              BlocGrisEsc(
                enfant: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        IconeLucide(
                          nom: 'check-circle-2',
                          couleur: PaletteEsc.texteSecondaire,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Demande envoyée à votre pasteur',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    BoutonSmartFidele(
                      label: 'Faire une autre demande',
                      style: BoutonSmartStyle.secondaire,
                      onPressed: _nouvelleDemande,
                    ),
                  ],
                ),
              ),
            ],
            FutureBuilder<ProfilEglise>(
              future: _presentationFuture,
              builder: (context, snapshot) {
                final nom = snapshot.data?.pasteurPrincipal;
                return LignePlateEsc(
                  icone: 'user',
                  titre: nom ?? 'Pasteur de mon église',
                  sousTitre: nom == null ? null : 'Pasteur de mon église',
                  separateur: false,
                );
              },
            ),
            const TitreSectionEsc(titre: 'Date et créneau'),
            const Text(
              'Date souhaitée',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
            ),
            const SizedBox(height: 8),
            BoutonSmartFidele(
              icone: 'calendar-days',
              label: _dateTexte,
              style: BoutonSmartStyle.secondaire,
              onPressed: _choisirDate,
            ),
            const SizedBox(height: 16),
            const Text(
              'Créneau',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
            ),
            const SizedBox(height: 8),
            _creneaux(),
            const TitreSectionEsc(titre: 'Motif du rendez-vous'),
            TextField(
              controller: _motifController,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(
                labelText: 'Motif du rendez-vous *',
              ),
              maxLines: 3,
            ),
          ],
        ),
      ),
      bottomNavigationBar:
          _envoye
              ? null
              : BoutonPrincipalBas(
                label: _envoi ? 'Envoi…' : 'Envoyer la demande',
                onPressed: _envoi ? null : _demander,
              ),
    );
  }
}
