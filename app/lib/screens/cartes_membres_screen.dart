import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import 'cotisations_admin_screen.dart';
import 'impression_cartes_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Entrée séparée côté église, nommée Membres, contenu cartes
/// intact, aucune fusion dans la liste Membres générale. Liste
/// plate des cartes des membres, sélection, petit Enregistrer,
/// un seul Imprimer, feuille liste, cartes ou cotisations.
/// Rien d'inventé : photo, nom et matricule viennent de
/// `GET /membres`, page par page (limite 100).
class CartesMembresScreen extends StatefulWidget {
  /// Intégré au segment Impression de Membres. Aucun titre doublé.
  /// Enregistrer et Imprimer restent visibles au dessus de la liste.
  final bool integre;

  const CartesMembresScreen({super.key, this.integre = false});

  @override
  State<CartesMembresScreen> createState() => _CartesMembresScreenState();
}

class _CartesMembresScreenState extends State<CartesMembresScreen> {
  late Future<List<Member>> _future;
  final _recherche = TextEditingController();
  String _filtre = '';
  final Set<String> _selection = {};

  @override
  void initState() {
    super.initState();
    _selection.addAll(context.read<PreferencesLocales>().selectionCartes);
    _future = _chargerToutes();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  /// Toutes les cartes, page par page (`GET /membres`, limite 100).
  Future<List<Member>> _chargerToutes() async {
    const limite = 100;
    final toutes = <Member>[];
    var total = 0;
    do {
      final page = await context.read<AppState>().api.getMembers(
        limit: limite,
        offset: toutes.length,
      );
      total = page.total;
      toutes.addAll(page.membres);
    } while (toutes.length < total && toutes.isNotEmpty);
    return toutes;
  }

  void _imprimer(List<Member> membres) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImpressionCartesScreen(membres: membres),
      ),
    );
  }

  void _choixImprimer(List<Member> membres) {
    final choisis =
        _selection.isEmpty
            ? membres
            : membres.where((m) => _selection.contains(m.id)).toList();
    showModalBottomSheet<void>(
      context: context,
      builder:
          (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.list_outlined),
                  title: const Text('Liste des membres'),
                  onTap: () {
                    Navigator.pop(context);
                    _imprimer(choisis);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Membres'),
                  onTap: () {
                    Navigator.pop(context);
                    _imprimer(choisis);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Cotisations'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.of(this.context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CotisationsAdminScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
    );
  }

  List<Member> _filtrees(List<Member> membres) {
    final q = _filtre.toLowerCase();
    if (q.isEmpty) return membres;
    return membres
        .where(
          (m) =>
              m.fullName.toLowerCase().contains(q) ||
              m.matricule.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // Poussé : une route poussée n’hérite pas du thème local de la
    // coquille, l’écran s’enveloppe lui-même dans le thème admin
    // (correction écarts web25).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar:
            widget.integre
                ? null
                : AppBarMaquette(
                  title: const Text('Membres'),
                  actions: [
                    BoutonEnregistrerPetit(
                      onPressed: () async {
                        await context
                            .read<PreferencesLocales>()
                            .definirSelectionCartes(_selection);
                        if (context.mounted) {
                          showSuccess(context, 'Sélection enregistrée.');
                        }
                      },
                    ),
                    const SizedBox(width: 6),
                    BoutonImprimer(
                      onPressed: () async {
                        final membres = _filtrees(await _future);
                        if (mounted) _choixImprimer(membres);
                      },
                    ),
                    const SizedBox(width: 14),
                  ],
                ),
        body:
            !state.isAdmin
                ? const EtatVideMaquette(message: 'Accès réservé.')
                : FutureBuilder<List<Member>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const AppLoading();
                    }
                    if (snapshot.hasError) {
                      return AppError(
                        message: snapshot.error.toString(),
                        onRetry:
                            () => setState(() => _future = _chargerToutes()),
                      );
                    }
                    final membres = _filtrees(snapshot.data!);
                    if (snapshot.data!.isEmpty) {
                      return const EtatVideMaquette(message: 'Aucun membre.');
                    }
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.integre) ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    BoutonEnregistrerPetit(
                                      onPressed: () async {
                                        await context
                                            .read<PreferencesLocales>()
                                            .definirSelectionCartes(_selection);
                                        if (context.mounted) {
                                          showSuccess(
                                            context,
                                            'Sélection enregistrée.',
                                          );
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    BoutonImprimer(
                                      onPressed: () async {
                                        final membres = _filtrees(
                                          await _future,
                                        );
                                        if (mounted) _choixImprimer(membres);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                              ],
                              RechercheMaquette(
                                controller: _recherche,
                                libelleAccessible:
                                    'Rechercher, nom ou matricule',
                                onChanged:
                                    (v) => setState(() => _filtre = v.trim()),
                              ),
                              TitreSectionMaquette(
                                titre: 'Cartes',
                                etiquette: '${membres.length}',
                                haut: 8,
                              ),
                            ],
                          ),
                        ),
                        if (membres.isEmpty)
                          const Expanded(
                            child: EtatVideMaquette(
                              message: 'Aucune carte pour cette recherche.',
                            ),
                          )
                        else
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                0,
                                14,
                                104,
                              ),
                              children: [
                                ListeMaquette(
                                  enfants: [
                                    for (var i = 0; i < membres.length; i++)
                                      _LigneCarte(
                                        membre: membres[i],
                                        separateur: i < membres.length - 1,
                                        onTap:
                                            () => setState(() {
                                              final id = membres[i].id;
                                              _selection.contains(id)
                                                  ? _selection.remove(id)
                                                  : _selection.add(id);
                                            }),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
      ),
    );
  }
}

/// Une ligne : photo, nom, matricule, QR en miniature, et le bouton
/// « Imprimer » qui ouvre la vue d'impression de cette seule carte.
class _LigneCarte extends StatelessWidget {
  final Member membre;
  final bool separateur;
  final VoidCallback onTap;

  const _LigneCarte({
    required this.membre,
    required this.separateur,
    required this.onTap,
  });

  String _qrData(BuildContext context) {
    final code = context.read<AppState>().church?.code;
    return code != null && code.isNotEmpty
        ? '$code:${membre.matricule}'
        : membre.matricule;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: PaletteEsc.boutonSecondaire,
                    backgroundImage:
                        membre.photoUrl != null
                            ? NetworkImage(membre.photoUrl!)
                            : null,
                    child:
                        membre.photoUrl == null
                            ? Text(
                              membre.fullName.isNotEmpty
                                  ? membre.fullName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: PaletteEsc.texte,
                              ),
                            )
                            : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NomUneLigne(
                          texte: membre.fullName,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        Text(
                          'Matricule : ${membre.matricule}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.styleCode.copyWith(
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: PaletteEsc.bordure),
                    ),
                    child: QrImageView(
                      data: _qrData(context),
                      version: QrVersions.auto,
                      size: 48,
                      backgroundColor: PaletteEsc.blanc,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: PaletteEsc.texte,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}
