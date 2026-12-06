import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'member_detail_screen.dart';
import 'package:provider/provider.dart';

/// Fiche d'un département (maquette Charismatic, mise en service,
/// 6 déc. 2026) : nom, code, nombre de membres, liste des membres
/// avec nom, matricule, statut, cellule et absences, ou un état vide
/// honnête quand le département n'a aucun membre. Aucun responsable
/// inventé : le modèle ne connaît pas de responsable par département.
/// Le retour (flèche de l'en-tête) revient à la liste des 16
/// départements, comme dans la maquette.
class DepartementDetailScreen extends StatefulWidget {
  /// Nom du département (catalogue validé des 16).
  final String departement;

  /// Code affiché, « D-01 » à « D-16 ».
  final String code;

  const DepartementDetailScreen({
    super.key,
    required this.departement,
    required this.code,
  });

  @override
  State<DepartementDetailScreen> createState() =>
      _DepartementDetailScreenState();
}

class _DepartementDetailScreenState extends State<DepartementDetailScreen> {
  late Future<MemberPage> _future;

  /// Absences par membre (fréquentation : statut « absent »),
  /// chargées une fois les membres connus, en parallèle.
  Map<String, int> _absences = {};

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<MemberPage> _charger() async {
    final page = await context.read<AppState>().api.getMembers(
          department: widget.departement,
          limit: 100,
        );
    _chargerAbsences(page.membres);
    return page;
  }

  Future<void> _chargerAbsences(List<Member> membres) async {
    final api = context.read<AppState>().api;
    final resultats = await Future.wait(
      membres.map((m) async {
        try {
          final frequentation = await api.getFrequentation(m.id);
          return MapEntry(
            m.id,
            frequentation.items.where((i) => i.statut == 'absent').length,
          );
        } catch (_) {
          return MapEntry(m.id, 0);
        }
      }),
    );
    if (mounted) {
      setState(() => _absences = Map.fromEntries(resultats));
    }
  }

  void _refresh() {
    setState(() {
      _absences = {};
      _future = _charger();
    });
  }

  /// Initiales du membre (2 lettres) : première lettre du prénom
  /// et du nom, ou 2 premières lettres si un seul mot.
  String _initiales(String nomComplet) {
    final parties =
        nomComplet
            .trim()
            .split(RegExp(r'\s+'))
            .where((e) => e.isNotEmpty)
            .toList();
    if (parties.isEmpty) return '?';
    if (parties.length == 1) {
      final mot = parties.first;
      return mot.length >= 2
          ? mot.substring(0, 2).toUpperCase()
          : mot.toUpperCase();
    }
    return (parties.first[0] + parties.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(title: Text(widget.departement)),
        body: FutureBuilder<MemberPage>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError) {
              return AppError(
                message: snapshot.error.toString(),
                onRetry: _refresh,
              );
            }
            final page = snapshot.data!;
            final membres = page.membres;
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '${widget.code} · ${page.total} membre${page.total > 1 ? 's' : ''}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PaletteAdmin.texteAttenue,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (membres.isEmpty)
                    const EmptyState(
                      icon: Icons.groups_outlined,
                      message:
                          'Aucun membre dans ce département.\n'
                          'Les membres du département apparaîtront ici.',
                    )
                  else
                    ...membres.map((m) {
                      final absences = _absences[m.id] ?? 0;
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: PaletteAdmin.surfaceDouce,
                            child: Text(
                              _initiales(m.fullName),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: PaletteAdmin.violet,
                              ),
                            ),
                          ),
                          title: Text(
                            m.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.matricule} · ${m.statutAffiche}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.styleCode.copyWith(
                                  fontSize: 11.5,
                                  color: PaletteAdmin.ambre,
                                ),
                              ),
                              if ((m.cellGroup ?? '').trim().isNotEmpty)
                                Text(
                                  m.cellGroup!.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: PaletteAdmin.texteAttenue,
                                  ),
                                ),
                            ],
                          ),
                          trailing:
                              absences > 0
                                  ? Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PaletteAdmin.orClair,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '$absences absence${absences > 1 ? 's' : ''}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: PaletteAdmin.ambre,
                                      ),
                                    ),
                                  )
                                  : const Icon(Icons.chevron_right),
                          onTap: () async {
                            final changed = await Navigator.of(
                              context,
                            ).push<bool>(
                              MaterialPageRoute(
                                builder:
                                    (_) => MemberDetailScreen(member: m),
                              ),
                            );
                            if (changed == true && mounted) _refresh();
                          },
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
