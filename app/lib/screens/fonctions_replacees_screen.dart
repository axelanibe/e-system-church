import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../models/gouvernance.dart';
import '../models/member.dart';
import '../models/serviteurs.dart';
import '../models/us_restantes.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';

/// Fonctions uniques des anciens écrans morts, replacées aux
/// portes de la maquette. Aucune fonction perdue. API réelle,
/// composants maquette, fond surface, lignes blanches, bleu seul.
Widget _ecranMaquette({
  required String titre,
  required Widget corps,
  Widget? action,
}) {
  return Scaffold(
    backgroundColor: PaletteEsc.surface,
    appBar: AppBarMaquette(
      title: Text(titre),
      actions: action == null ? null : [action],
    ),
    body: corps,
  );
}

Widget _liste(List<Widget> enfants) {
  return RefreshIndicator(
    onRefresh: () async {},
    child: ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: enfants,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _boutonPrincipal(String libelle, VoidCallback? onTap) {
  return FilledButton(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: PaletteEsc.bleu,
      foregroundColor: PaletteEsc.blanc,
      minimumSize: const Size(44, 52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Text(
      libelle,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}

Future<bool> _confirmer(
  BuildContext context,
  String titre,
  String texte,
) async {
  final oui = await showDialog<bool>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(titre),
          content: Text(texte),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Garder'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
  );
  return oui == true;
}

/// Promesses de don, porte Finances, Rapports.
class PromessesDonScreen extends StatefulWidget {
  const PromessesDonScreen({super.key});
  @override
  State<PromessesDonScreen> createState() => _PromessesDonScreenState();
}

class _PromessesDonScreenState extends State<PromessesDonScreen> {
  late Future<List<Promesse>> _future;
  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getPromesses();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getPromesses();
  });

  Future<void> _creer() async {
    final api = context.read<AppState>().api;
    List<Member> membres = const [];
    try {
      membres = (await api.getMembers(limit: 100)).membres;
    } catch (_) {}
    if (!mounted) return;
    String? membreId = membres.isEmpty ? null : membres.first.id;
    final montant = TextEditingController();
    final versements = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setD) => AlertDialog(
                  title: const Text('Nouvelle promesse'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: membreId,
                        decoration: const InputDecoration(labelText: 'Membre'),
                        items: [
                          for (final m in membres)
                            DropdownMenuItem(
                              value: m.id,
                              child: Text(m.fullName),
                            ),
                        ],
                        onChanged: (v) => setD(() => membreId = v),
                      ),
                      TextField(
                        controller: montant,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Montant total FCFA',
                        ),
                      ),
                      TextField(
                        controller: versements,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Nombre de versements',
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    final total = int.tryParse(montant.text.trim()) ?? 0;
    if (membreId == null || total <= 0) {
      showApiError(context, 'Membre et montant requis.');
      return;
    }
    try {
      await api.createPromesse(
        memberId: membreId!,
        montantTotalFcfa: total,
        nbVersements: int.tryParse(versements.text.trim()) ?? 1,
      );
      if (mounted) showSuccess(context, 'Promesse enregistrée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _annuler(Promesse p) async {
    if (!await _confirmer(
      context,
      'Annuler cette promesse ?',
      'Le reste ne sera plus attendu.',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<AppState>().api.annulerPromesse(p.id);
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ecranMaquette(
      titre: 'Promesses de don',
      corps: FutureBuilder<List<Promesse>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(message: '${snap.error}', onRetry: _refresh);
          }
          final items = snap.data ?? const [];
          return _liste([
            if (items.isEmpty)
              const EtatVideMaquette(message: 'Aucune promesse de don.')
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < items.length; i++)
                    LigneMaquette(
                      icone: 'heart',
                      titre:
                          items[i].membreNom ??
                          formatFcfa(items[i].montantTotalFcfa),
                      sousTitre:
                          '${formatFcfa(items[i].recuFcfa)} reçu, '
                          '${formatFcfa(items[i].resteFcfa)} reste, '
                          '${items[i].statut}',
                      valeur: formatFcfa(items[i].montantTotalFcfa),
                      separateur: i < items.length - 1,
                      onTap:
                          items[i].estEnCours ? () => _annuler(items[i]) : null,
                    ),
                ],
              ),
            const SizedBox(height: 8),
            _boutonPrincipal('Nouvelle promesse', _creer),
          ]);
        },
      ),
    );
  }
}

/// Dons en nature, porte Finances, Rapports.
class DonsNatureScreen extends StatefulWidget {
  const DonsNatureScreen({super.key});
  @override
  State<DonsNatureScreen> createState() => _DonsNatureScreenState();
}

class _DonsNatureScreenState extends State<DonsNatureScreen> {
  late Future<List<DonNature>> _future;
  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getDonsNature();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getDonsNature();
  });

  Future<void> _creer() async {
    final description = TextEditingController();
    final quantite = TextEditingController(text: '1');
    var type = 'materiel';
    var anonyme = false;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setD) => AlertDialog(
                  title: const Text('Don en nature'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: description,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                        ),
                      ),
                      TextField(
                        controller: quantite,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Quantité',
                        ),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: type,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: const [
                          DropdownMenuItem(
                            value: 'materiel',
                            child: Text('Matériel'),
                          ),
                          DropdownMenuItem(
                            value: 'nourriture',
                            child: Text('Nourriture'),
                          ),
                          DropdownMenuItem(
                            value: 'temps',
                            child: Text('Temps'),
                          ),
                        ],
                        onChanged: (v) => setD(() => type = v ?? type),
                      ),
                      SwitchListTile(
                        title: const Text('Anonyme'),
                        value: anonyme,
                        onChanged: (v) => setD(() => anonyme = v),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    if (description.text.trim().isEmpty) {
      showApiError(context, 'Description requise.');
      return;
    }
    try {
      await context.read<AppState>().api.createDonNature(
        description: description.text.trim(),
        quantite: int.tryParse(quantite.text.trim()) ?? 1,
        typeDon: type,
        anonyme: anonyme,
      );
      if (mounted) showSuccess(context, 'Don en nature enregistré.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ecranMaquette(
      titre: 'Dons en nature',
      corps: FutureBuilder<List<DonNature>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(message: '${snap.error}', onRetry: _refresh);
          }
          final items = snap.data ?? const [];
          return _liste([
            if (items.isEmpty)
              const EtatVideMaquette(message: 'Aucun don en nature.')
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < items.length; i++)
                    LigneMaquette(
                      icone: 'heart',
                      titre: items[i].description,
                      sousTitre:
                          '${items[i].quantite} ${items[i].unite ?? ''}, '
                          '${items[i].anonyme ? 'Anonyme' : items[i].membreNom ?? items[i].typeDon}, '
                          '${items[i].dateDon}',
                      separateur: i < items.length - 1,
                    ),
                ],
              ),
            const SizedBox(height: 8),
            _boutonPrincipal('Nouveau don en nature', _creer),
          ]);
        },
      ),
    );
  }
}

/// Alertes du réseau, église mère, porte Finances, Rapports.
class AlertesMereScreen extends StatefulWidget {
  const AlertesMereScreen({super.key});
  @override
  State<AlertesMereScreen> createState() => _AlertesMereScreenState();
}

class _AlertesMereScreenState extends State<AlertesMereScreen> {
  late Future<List<AlerteMere>> _future;
  bool _enCours = false;
  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getAlertesMere();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getAlertesMere();
  });

  String _libelle(String type) => switch (type) {
    'inactive' => 'Annexe inactive',
    'baisse_contributions' => 'Baisse des contributions',
    'rapport_manquant' => 'Rapport manquant',
    _ => type,
  };

  Future<void> _detecter() async {
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.detecterAlertes();
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _traiter(AlerteMere a) async {
    try {
      await context.read<AppState>().api.traiterAlerte(a.id);
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ecranMaquette(
      titre: 'Alertes du réseau',
      corps: FutureBuilder<List<AlerteMere>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(message: '${snap.error}', onRetry: _refresh);
          }
          final items = snap.data ?? const [];
          return _liste([
            if (items.isEmpty)
              const EtatVideMaquette(message: 'Aucune alerte.')
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < items.length; i++)
                    LigneMaquette(
                      icone: 'bell',
                      titre: _libelle(items[i].type),
                      sousTitre:
                          '${items[i].annexeNom ?? 'Annexe'}, '
                          '${items[i].periode}, ${items[i].statut}',
                      valeur: items[i].estOuverte ? 'Traiter' : null,
                      separateur: i < items.length - 1,
                      onTap:
                          items[i].estOuverte ? () => _traiter(items[i]) : null,
                    ),
                ],
              ),
            const SizedBox(height: 8),
            _boutonPrincipal(
              'Détecter les alertes',
              _enCours ? null : _detecter,
            ),
          ]);
        },
      ),
    );
  }
}

/// Documents classés, porte Gouvernance, Conseil.
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});
  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  late Future<List<GouvernanceDocument>> _future;
  final _recherche = TextEditingController();
  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getDocuments();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  void _refresh() => setState(
    () =>
        _future = context.read<AppState>().api.getDocuments(
          q: _recherche.text.trim().isEmpty ? null : _recherche.text.trim(),
        ),
  );

  Future<void> _creer() async {
    final titre = TextEditingController();
    final reference = TextEditingController();
    var categorie = 'autre';
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setD) => AlertDialog(
                  title: const Text('Nouveau document'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titre,
                        decoration: const InputDecoration(labelText: 'Titre'),
                      ),
                      TextField(
                        controller: reference,
                        decoration: const InputDecoration(
                          labelText: 'Référence',
                        ),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: categorie,
                        decoration: const InputDecoration(
                          labelText: 'Catégorie',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'statuts',
                            child: Text('Statuts'),
                          ),
                          DropdownMenuItem(
                            value: 'reglement',
                            child: Text('Règlement'),
                          ),
                          DropdownMenuItem(
                            value: 'decision',
                            child: Text('Décision'),
                          ),
                          DropdownMenuItem(
                            value: 'courrier',
                            child: Text('Courrier'),
                          ),
                          DropdownMenuItem(
                            value: 'modele',
                            child: Text('Modèle'),
                          ),
                          DropdownMenuItem(
                            value: 'autre',
                            child: Text('Autre'),
                          ),
                        ],
                        onChanged:
                            (v) => setD(() => categorie = v ?? categorie),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    if (titre.text.trim().isEmpty) {
      showApiError(context, 'Titre requis.');
      return;
    }
    try {
      await context.read<AppState>().api.createDocument(
        titre: titre.text.trim(),
        categorie: categorie,
        reference: reference.text.trim().isEmpty ? null : reference.text.trim(),
      );
      if (mounted) showSuccess(context, 'Document enregistré.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimer(GouvernanceDocument d) async {
    if (!await _confirmer(context, 'Supprimer ce document ?', d.titre)) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteDocument(d.id);
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ecranMaquette(
      titre: 'Documents',
      corps: FutureBuilder<List<GouvernanceDocument>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(message: '${snap.error}', onRetry: _refresh);
          }
          final items = snap.data ?? const [];
          return _liste([
            RechercheMaquette(
              controller: _recherche,
              libelleAccessible: 'Rechercher un document',
              onChanged: (_) => _refresh(),
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              const EtatVideMaquette(message: 'Aucun document.')
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < items.length; i++)
                    LigneMaquette(
                      icone: 'file-text',
                      titre: items[i].titre,
                      sousTitre:
                          '${items[i].categorieLabel}, ${items[i].sensLabel}'
                          '${items[i].reference == null ? '' : ', ${items[i].reference}'}',
                      valeur: 'Supprimer',
                      separateur: i < items.length - 1,
                      onTap: () => _supprimer(items[i]),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            _boutonPrincipal('Nouveau document', _creer),
          ]);
        },
      ),
    );
  }
}

/// Serviteurs et planning, porte Membres, Départements.
class ServiteursScreen extends StatefulWidget {
  const ServiteursScreen({super.key});
  @override
  State<ServiteursScreen> createState() => _ServiteursScreenState();
}

class _ServiteursScreenState extends State<ServiteursScreen> {
  late Future<(List<Serviteur>, List<PlanningServiteur>, List<Member>)> _future;
  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<(List<Serviteur>, List<PlanningServiteur>, List<Member>)>
  _charger() async {
    final api = context.read<AppState>().api;
    final serviteurs = await api.getServiteurs();
    final planning = await api.getPlanningServiteurs();
    List<Member> membres = const [];
    try {
      membres = (await api.getMembers(limit: 100)).membres;
    } catch (_) {}
    return (serviteurs, planning, membres);
  }

  void _refresh() => setState(() {
    _future = _charger();
  });

  Future<void> _supprimer(Serviteur s) async {
    if (!await _confirmer(
      context,
      'Retirer ce serviteur ?',
      'Son planning reste dans l’historique.',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteServiteur(s.id);
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ecranMaquette(
      titre: 'Serviteurs',
      corps: FutureBuilder<
        (List<Serviteur>, List<PlanningServiteur>, List<Member>)
      >(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(message: '${snap.error}', onRetry: _refresh);
          }
          final (serviteurs, planning, membres) = snap.data!;
          String nom(String memberId) {
            for (final m in membres) {
              if (m.id == memberId) return m.fullName;
            }
            return 'Serviteur';
          }

          return _liste([
            const TitreSectionMaquette(titre: 'Serviteurs', haut: 0),
            if (serviteurs.isEmpty)
              const EtatVideMaquette(message: 'Aucun serviteur.')
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < serviteurs.length; i++)
                    LigneMaquette(
                      icone: 'users',
                      titre: nom(serviteurs[i].memberId),
                      sousTitre:
                          '${serviteurs[i].role}'
                          '${serviteurs[i].disponibilite == null ? '' : ', ${serviteurs[i].disponibilite}'}',
                      valeur: 'Retirer',
                      separateur: i < serviteurs.length - 1,
                      onTap: () => _supprimer(serviteurs[i]),
                    ),
                ],
              ),
            const TitreSectionMaquette(titre: 'Planning'),
            if (planning.isEmpty)
              const EtatVideMaquette(message: 'Aucun service planifié.')
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < planning.length; i++)
                    LigneMaquette(
                      icone: 'calendar-days',
                      titre: planning[i].dateService,
                      sousTitre:
                          '${planning[i].roleService ?? 'Service'}, '
                          '${planning[i].statutLabel}',
                      separateur: i < planning.length - 1,
                    ),
                ],
              ),
          ]);
        },
      ),
    );
  }
}

/// Carte dans le portefeuille, porte Réglages fidèle.
/// Aucun compte Wallet branché, la note du serveur reste visible.
class CartePortefeuilleScreen extends StatefulWidget {
  const CartePortefeuilleScreen({super.key});
  @override
  State<CartePortefeuilleScreen> createState() =>
      _CartePortefeuilleScreenState();
}

class _CartePortefeuilleScreenState extends State<CartePortefeuilleScreen> {
  late Future<CartePortefeuille> _future;
  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getCartePortefeuille();
  }

  void _refresh() => setState(
    () => _future = context.read<AppState>().api.getCartePortefeuille(),
  );

  @override
  Widget build(BuildContext context) {
    return _ecranMaquette(
      titre: 'Carte portefeuille',
      corps: FutureBuilder<CartePortefeuille>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(message: '${snap.error}', onRetry: _refresh);
          }
          final c = snap.data!;
          return _liste([
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: PaletteEsc.bleuProfond,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.nom,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${c.egliseNom} · ${c.egliseCode}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                  if (c.matricule != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      c.matricule!,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            ListeMaquette(
              enfants: [
                LigneMaquette(
                  icone: 'id-card',
                  titre: c.fonction ?? 'Membre',
                  sousTitre: c.telephone,
                ),
                LigneMaquette(
                  icone: 'wallet',
                  titre:
                      c.compteWallet == null
                          ? 'Portefeuille non branché'
                          : 'Portefeuille branché',
                  sousTitre: c.note.isEmpty ? null : c.note,
                  separateur: false,
                ),
              ],
            ),
          ]);
        },
      ),
    );
  }
}
