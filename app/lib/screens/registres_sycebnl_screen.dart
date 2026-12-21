import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/depot_sycebnl.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/finances_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../config/icones_lucide.dart';

/// Écran « Registres SYCEBNL » (tranche dépôt SYCEBNL, migration 043) :
/// quatre onglets pour saisir et gérer les registres qui rendent les
/// états SYCEBNL complets : immobilisations, dettes, créances, notes
/// annexes. Écriture réservée à l'admin de l'église ; le trésorier
/// lit les registres.
class RegistresSycebnlScreen extends StatelessWidget {
  const RegistresSycebnlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final nom = RapportVerrouilleMaquette.nomCourtModele(
      context.watch<AppState>().church?.paysRapportIso,
      context.watch<AppState>().church?.modeleFinancier,
    );
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBarMaquette(
            title: Text('Registres $nom'),
            bottom: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'Immobilisations'),
                Tab(text: 'Dettes'),
                Tab(text: 'Créances'),
                Tab(text: 'Notes annexes'),
              ],
            ),
          ),
          body: const TabBarView(
            children: [
              _OngletImmobilisations(),
              _OngletDettes(),
              _OngletCreances(),
              _OngletNotesAnnexes(),
            ],
          ),
        ),
      ),
    );
  }
}

bool _correspondRegistre(String requete, String texte) {
  final q = normaliserSansAccentsMaquette(requete.trim());
  if (q.isEmpty) return true;
  return normaliserSansAccentsMaquette(texte).contains(q);
}

/// Recherche et plus, avant toute liste de registre.
class _EnteteRegistre extends StatelessWidget {
  final TextEditingController controller;
  final String libelle;
  final ValueChanged<String> onChanged;
  final String tooltipPlus;
  final VoidCallback onPlus;
  const _EnteteRegistre({
    required this.controller,
    required this.libelle,
    required this.onChanged,
    required this.tooltipPlus,
    required this.onPlus,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: RechercheMaquette(
              controller: controller,
              libelleAccessible: libelle,
              onChanged: onChanged,
            ),
          ),
          const SizedBox(width: 8),
          BoutonCreationPlus(tooltip: tooltipPlus, onPressed: onPlus),
        ],
      ),
    );
  }
}

/// Filtres compacts avec compteurs, une seule ligne défilante.
class _PucesRegistre extends StatelessWidget {
  final List<(String, String, int)> options;
  final String valeur;
  final ValueChanged<String> onChanged;
  const _PucesRegistre({
    required this.options,
    required this.valeur,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Material(
              color:
                  valeur == options[i].$1 ? PaletteEsc.bleu : PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onChanged(options[i].$1),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Text(
                    '${options[i].$2} · ${options[i].$3}',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color:
                          valeur == options[i].$1
                              ? PaletteEsc.blanc
                              : PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Chiffres/// Chiffres d'abord. Nombre et total dans une seule carte
/// compacte, séparés par un trait fin.
class _ChiffresRegistre extends StatelessWidget {
  final int nombre;
  final String totalLibelle;
  final String total;
  const _ChiffresRegistre({
    required this.nombre,
    required this.totalLibelle,
    required this.total,
  });
  Widget _valeur(String valeur, String libelle) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            valeur,
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        Text(
          libelle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11.5,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _valeur('$nombre', 'Lignes'),
          Container(
            width: 1,
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: PaletteEsc.ligne,
          ),
          _valeur(total, totalLibelle),
        ],
      ),
    );
  }
}

/// Ligne compacte/// Ligne compacte. Modifier et Supprimer en trois points.
class _LigneRegistre extends StatelessWidget {
  final String titre;
  final String sousTitre;
  final String valeur;
  final bool separateur;
  final VoidCallback onModifier;
  final VoidCallback onSupprimer;
  const _LigneRegistre({
    required this.titre,
    required this.sousTitre,
    required this.valeur,
    this.separateur = true,
    required this.onModifier,
    required this.onSupprimer,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border:
            separateur
                ? const Border(bottom: BorderSide(color: PaletteEsc.ligne))
                : null,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    titre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  if (sousTitre.isNotEmpty)
                    Text(
                      sousTitre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 124),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  valeur,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Plus d’actions',
              icon: const IconeLucide(
                nom: 'more-horizontal',
                taille: 22,
                couleur: PaletteEsc.texteSecondaire,
              ),
              onSelected: (v) {
                if (v == 'modifier') {
                  onModifier();
                } else {
                  onSupprimer();
                }
              },
              itemBuilder:
                  (_) => const [
                    PopupMenuItem(value: 'modifier', child: Text('Modifier')),
                    PopupMenuItem(value: 'supprimer', child: Text('Supprimer')),
                  ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Vide compact, message et création directe, aucun grand blanc.
Widget _rienRegistre({
  String message = 'Rien ici',
  String? actionLabel,
  VoidCallback? onAction,
}) => Container(
  padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
  decoration: BoxDecoration(
    color: PaletteEsc.blanc,
    borderRadius: BorderRadius.circular(16),
  ),
  child: Column(
    children: [
      Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
      if (actionLabel != null && onAction != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            foregroundColor: PaletteEsc.bleu,
          ),
          child: Text(
            actionLabel,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
    ],
  ),
);

/// Lignes groupées dans une seule carte blanche, traits fins.
Widget _groupeRegistre(List<Widget> lignes) => Container(
  decoration: BoxDecoration(
    color: PaletteEsc.blanc,
    borderRadius: BorderRadius.circular(16),
  ),
  clipBehavior: Clip.antiAlias,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: lignes,
  ),
);

/// Responsable des registres, même Qui gère que Finances,
/// mère et tutelle identiques, en bas de chaque onglet.
class _ResponsableRegistre extends StatelessWidget {
  const _ResponsableRegistre();

  @override
  Widget build(BuildContext context) {
    return const QuiGereFinancesMaquette();
  }
}

int? _entier(String texte) {
  final v = int.tryParse(texte.trim().replaceAll(' ', ''));
  return v;
}

/// Dialogue « Nouvelle immobilisation » (ou modification) : libellé,
/// date d'acquisition, valeur d'acquisition, amortissement cumulé.
/// La valeur nette se calcule (valeur moins amortissement).
Future<void> _ouvrirImmobilisation(
  BuildContext context, {
  Immobilisation? immobilisation,
  VoidCallback? onEnregistre,
}) async {
  final api = context.read<AppState>().api;
  final libelleController = TextEditingController(
    text: immobilisation?.libelle ?? '',
  );
  final dateController = TextEditingController(
    text: immobilisation?.dateAcquisition ?? '',
  );
  final valeurController = TextEditingController(
    text:
        immobilisation == null
            ? ''
            : immobilisation.valeurAcquisition.toString(),
  );
  final amortissementController = TextEditingController(
    text:
        immobilisation == null
            ? '0'
            : immobilisation.amortissementCumule.toString(),
  );
  await showCreateDialog(
    context: context,
    title:
        immobilisation == null
            ? 'Nouvelle immobilisation'
            : 'Modifier l’immobilisation',
    saveLabel:
        immobilisation == null ? 'Créer l’immobilisation' : 'Enregistrer',
    fields: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: libelleController,
        label: 'Libellé *',
        aide: 'Ex. Temple, terrain, véhicule',
      ),
      dialogDateField(
        context: context,
        controller: dateController,
        label: 'Date d’acquisition *',
      ),
      dialogTextField(
        controller: valeurController,
        label: 'Valeur d’acquisition (FCFA) *',
        aide: 'Ex. 10000000',
        keyboardType: TextInputType.number,
      ),
      dialogTextField(
        controller: amortissementController,
        label: 'Amortissement cumulé (FCFA)',
        aide: '0 si le bien n’est pas amorti.',
        keyboardType: TextInputType.number,
      ),
    ],
    isValid: () {
      final valeur = _entier(valeurController.text);
      final amortissement = _entier(amortissementController.text) ?? 0;
      return libelleController.text.trim().length >= 2 &&
          dateController.text.trim().isNotEmpty &&
          valeur != null &&
          valeur > 0 &&
          amortissement >= 0 &&
          amortissement <= valeur;
    },
    messageInvalide:
        'Entrez un libellé (2 lettres au minimum), une date, une valeur positive, et un amortissement inférieur ou égal à la valeur.',
    onSave: () async {
      try {
        final valeur = _entier(valeurController.text)!;
        final amortissement = _entier(amortissementController.text) ?? 0;
        if (immobilisation == null) {
          await api.createImmobilisation(
            libelle: libelleController.text.trim(),
            dateAcquisition: dateController.text.trim(),
            valeurAcquisition: valeur,
            amortissementCumule: amortissement,
          );
          if (context.mounted) {
            showSuccess(context, 'Immobilisation créée.');
          }
        } else {
          await api.updateImmobilisation(
            immobilisation.id,
            libelle: libelleController.text.trim(),
            dateAcquisition: dateController.text.trim(),
            valeurAcquisition: valeur,
            amortissementCumule: amortissement,
          );
          if (context.mounted) {
            showSuccess(context, 'Immobilisation mise à jour.');
          }
        }
        onEnregistre?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

class _OngletImmobilisations extends StatefulWidget {
  const _OngletImmobilisations();

  @override
  State<_OngletImmobilisations> createState() => _OngletImmobilisationsState();
}

class _OngletImmobilisationsState extends State<_OngletImmobilisations> {
  late Future<List<Immobilisation>> _future;
  final _rechercheController = TextEditingController();
  String _requete = '';
  String _filtre = 'toutes';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getImmobilisations();
    });
  }

  Future<void> _supprimer(Immobilisation immobilisation) async {
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement l’immobilisation « ${immobilisation.libelle} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteImmobilisation(
        immobilisation.id,
      );
      if (mounted) showSuccess(context, 'Immobilisation supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final devise = context.read<AppState>().devise;
    return Container(
      color: PaletteEsc.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EnteteRegistre(
            controller: _rechercheController,
            libelle: 'Rechercher une immobilisation',
            onChanged: (v) => setState(() => _requete = v),
            tooltipPlus: 'Nouvelle immobilisation',
            onPlus:
                () => _ouvrirImmobilisation(context, onEnregistre: _refresh),
          ),
          Expanded(
            child: FutureBuilder<List<Immobilisation>>(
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
                final toutes = snapshot.data ?? [];
                if (toutes.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _rienRegistre(
                        message: 'Aucune immobilisation enregistrée',
                        actionLabel: 'Nouvelle immobilisation',
                        onAction:
                            () => _ouvrirImmobilisation(
                              context,
                              onEnregistre: _refresh,
                            ),
                      ),
                      const _ResponsableRegistre(),
                    ],
                  );
                }
                final amorties =
                    toutes.where((i) => i.amortissementCumule > 0).length;
                final affichees =
                    toutes.where((i) {
                      if (_filtre == 'amorties' && i.amortissementCumule == 0) {
                        return false;
                      }
                      if (_filtre == 'non_amorties' &&
                          i.amortissementCumule > 0) {
                        return false;
                      }
                      return _correspondRegistre(
                        _requete,
                        '${i.libelle} ${i.dateAffichee}',
                      );
                    }).toList();
                final totalNet = affichees.fold<int>(
                  0,
                  (t, i) => t + i.valeurNette,
                );
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _PucesRegistre(
                        valeur: _filtre,
                        onChanged: (v) => setState(() => _filtre = v),
                        options: [
                          ('toutes', 'Toutes', toutes.length),
                          ('amorties', 'Amorties', amorties),
                          (
                            'non_amorties',
                            'Non amorties',
                            toutes.length - amorties,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ChiffresRegistre(
                        nombre: affichees.length,
                        totalLibelle: 'Valeur nette',
                        total: formatMontant(totalNet, devise),
                      ),
                      const SizedBox(height: 10),
                      if (affichees.isEmpty) ...[
                        _rienRegistre(),
                        const _ResponsableRegistre(),
                      ] else
                        _groupeRegistre([
                          for (final (i, immo) in affichees.indexed)
                            _LigneRegistre(
                              separateur: i < affichees.length - 1,
                              titre: immo.libelle,
                              sousTitre:
                                  immo.amortissementCumule > 0
                                      ? '${immo.dateAffichee}, amorti'
                                      : immo.dateAffichee,
                              valeur: formatMontant(immo.valeurNette, devise),
                              onModifier:
                                  () => _ouvrirImmobilisation(
                                    context,
                                    immobilisation: immo,
                                    onEnregistre: _refresh,
                                  ),
                              onSupprimer: () => _supprimer(immo),
                            ),
                        ]),
                      const _ResponsableRegistre(),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialogue « Nouvelle dette » (ou modification) : libellé, montant,
/// échéance facultative, statut en cours ou soldée.
Future<void> _ouvrirDette(
  BuildContext context, {
  Dette? dette,
  VoidCallback? onEnregistre,
}) async {
  final api = context.read<AppState>().api;
  final libelleController = TextEditingController(text: dette?.libelle ?? '');
  final montantController = TextEditingController(
    text: dette == null ? '' : dette.montant.toString(),
  );
  final echeanceController = TextEditingController(text: dette?.echeance ?? '');
  String statut = dette?.statut ?? 'en_cours';
  await showCreateDialog(
    context: context,
    title: dette == null ? 'Nouvelle dette' : 'Modifier la dette',
    saveLabel: dette == null ? 'Créer la dette' : 'Enregistrer',
    fields: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: libelleController,
        label: 'Libellé *',
        aide: 'Ex. Emprunt travaux, fournisseur',
      ),
      dialogTextField(
        controller: montantController,
        label: 'Montant (FCFA) *',
        aide: 'Ex. 500000',
        keyboardType: TextInputType.number,
      ),
      dialogDateField(
        context: context,
        controller: echeanceController,
        label: 'Échéance',
      ),
      dialogDropdown<String>(
        value: statut,
        label: 'Statut',
        options: const {'en_cours': 'En cours', 'soldee': 'Soldée'},
        onChanged: (v) => statut = v ?? 'en_cours',
      ),
    ],
    isValid: () {
      final montant = _entier(montantController.text);
      return libelleController.text.trim().length >= 2 &&
          montant != null &&
          montant > 0;
    },
    messageInvalide:
        'Entrez un libellé (2 lettres au minimum) et un montant positif.',
    onSave: () async {
      try {
        final montant = _entier(montantController.text)!;
        final echeance = echeanceController.text.trim();
        if (dette == null) {
          await api.createDette(
            libelle: libelleController.text.trim(),
            montant: montant,
            echeance: echeance.isEmpty ? null : echeance,
            statut: statut,
          );
          if (context.mounted) showSuccess(context, 'Dette créée.');
        } else {
          await api.updateDette(
            dette.id,
            libelle: libelleController.text.trim(),
            montant: montant,
            echeance: echeance.isEmpty ? null : echeance,
            statut: statut,
          );
          if (context.mounted) showSuccess(context, 'Dette mise à jour.');
        }
        onEnregistre?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

class _OngletDettes extends StatefulWidget {
  const _OngletDettes();

  @override
  State<_OngletDettes> createState() => _OngletDettesState();
}

class _OngletDettesState extends State<_OngletDettes> {
  late Future<List<Dette>> _future;
  final _rechercheController = TextEditingController();
  String _requete = '';
  String _filtre = 'toutes';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getDettes();
    });
  }

  Future<void> _supprimer(Dette dette) async {
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement la dette « ${dette.libelle} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteDette(dette.id);
      if (mounted) showSuccess(context, 'Dette supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final devise = context.read<AppState>().devise;
    return Container(
      color: PaletteEsc.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EnteteRegistre(
            controller: _rechercheController,
            libelle: 'Rechercher une dette',
            onChanged: (v) => setState(() => _requete = v),
            tooltipPlus: 'Nouvelle dette',
            onPlus: () => _ouvrirDette(context, onEnregistre: _refresh),
          ),
          Expanded(
            child: FutureBuilder<List<Dette>>(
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
                final toutes = snapshot.data ?? [];
                if (toutes.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _rienRegistre(
                        message: 'Aucune dette enregistrée',
                        actionLabel: 'Nouvelle dette',
                        onAction:
                            () => _ouvrirDette(context, onEnregistre: _refresh),
                      ),
                      const _ResponsableRegistre(),
                    ],
                  );
                }
                final enCours = toutes.where((d) => !d.estSoldee).length;
                final affichees =
                    toutes.where((d) {
                        if (_filtre == 'en_cours' && d.estSoldee) return false;
                        if (_filtre == 'soldees' && !d.estSoldee) return false;
                        return _correspondRegistre(
                          _requete,
                          '${d.libelle} ${d.statutLibelle} ${d.echeanceAffichee}',
                        );
                      }).toList()
                      ..sort((a, b) {
                        if (a.estSoldee != b.estSoldee) {
                          return a.estSoldee ? 1 : -1;
                        }
                        final ea = a.echeance ?? '9999';
                        final eb = b.echeance ?? '9999';
                        return ea.compareTo(eb);
                      });
                final total = affichees
                    .where((d) => !d.estSoldee)
                    .fold<int>(0, (t, d) => t + d.montant);
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _PucesRegistre(
                        valeur: _filtre,
                        onChanged: (v) => setState(() => _filtre = v),
                        options: [
                          ('toutes', 'Toutes', toutes.length),
                          ('en_cours', 'En cours', enCours),
                          ('soldees', 'Soldées', toutes.length - enCours),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ChiffresRegistre(
                        nombre: affichees.length,
                        totalLibelle: 'Total en cours',
                        total: formatMontant(total, devise),
                      ),
                      const SizedBox(height: 10),
                      if (affichees.isEmpty) ...[
                        _rienRegistre(),
                        const _ResponsableRegistre(),
                      ] else
                        _groupeRegistre([
                          for (final (i, d) in affichees.indexed)
                            _LigneRegistre(
                              separateur: i < affichees.length - 1,
                              titre: d.libelle,
                              sousTitre:
                                  '${d.echeanceAffichee}, ${d.statutLibelle}',
                              valeur: formatMontant(d.montant, devise),
                              onModifier:
                                  () => _ouvrirDette(
                                    context,
                                    dette: d,
                                    onEnregistre: _refresh,
                                  ),
                              onSupprimer: () => _supprimer(d),
                            ),
                        ]),
                      const _ResponsableRegistre(),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialogue « Nouvelle créance » (ou modification) : libellé, montant,
/// échéance facultative, statut en cours ou soldée.
Future<void> _ouvrirCreance(
  BuildContext context, {
  Creance? creance,
  VoidCallback? onEnregistre,
}) async {
  final api = context.read<AppState>().api;
  final libelleController = TextEditingController(text: creance?.libelle ?? '');
  final montantController = TextEditingController(
    text: creance == null ? '' : creance.montant.toString(),
  );
  final echeanceController = TextEditingController(
    text: creance?.echeance ?? '',
  );
  String statut = creance?.statut ?? 'en_cours';
  await showCreateDialog(
    context: context,
    title: creance == null ? 'Nouvelle créance' : 'Modifier la créance',
    saveLabel: creance == null ? 'Créer la créance' : 'Enregistrer',
    fields: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: libelleController,
        label: 'Libellé *',
        aide: 'Ex. Loyer à recevoir, avance',
      ),
      dialogTextField(
        controller: montantController,
        label: 'Montant (FCFA) *',
        aide: 'Ex. 100000',
        keyboardType: TextInputType.number,
      ),
      dialogDateField(
        context: context,
        controller: echeanceController,
        label: 'Échéance',
      ),
      dialogDropdown<String>(
        value: statut,
        label: 'Statut',
        options: const {'en_cours': 'En cours', 'soldee': 'Soldée'},
        onChanged: (v) => statut = v ?? 'en_cours',
      ),
    ],
    isValid: () {
      final montant = _entier(montantController.text);
      return libelleController.text.trim().length >= 2 &&
          montant != null &&
          montant > 0;
    },
    messageInvalide:
        'Entrez un libellé (2 lettres au minimum) et un montant positif.',
    onSave: () async {
      try {
        final montant = _entier(montantController.text)!;
        final echeance = echeanceController.text.trim();
        if (creance == null) {
          await api.createCreance(
            libelle: libelleController.text.trim(),
            montant: montant,
            echeance: echeance.isEmpty ? null : echeance,
            statut: statut,
          );
          if (context.mounted) showSuccess(context, 'Créance créée.');
        } else {
          await api.updateCreance(
            creance.id,
            libelle: libelleController.text.trim(),
            montant: montant,
            echeance: echeance.isEmpty ? null : echeance,
            statut: statut,
          );
          if (context.mounted) {
            showSuccess(context, 'Créance mise à jour.');
          }
        }
        onEnregistre?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

class _OngletCreances extends StatefulWidget {
  const _OngletCreances();

  @override
  State<_OngletCreances> createState() => _OngletCreancesState();
}

class _OngletCreancesState extends State<_OngletCreances> {
  late Future<List<Creance>> _future;
  final _rechercheController = TextEditingController();
  String _requete = '';
  String _filtre = 'toutes';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getCreances();
    });
  }

  Future<void> _supprimer(Creance creance) async {
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement la créance « ${creance.libelle} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteCreance(creance.id);
      if (mounted) showSuccess(context, 'Créance supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final devise = context.read<AppState>().devise;
    return Container(
      color: PaletteEsc.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EnteteRegistre(
            controller: _rechercheController,
            libelle: 'Rechercher une créance',
            onChanged: (v) => setState(() => _requete = v),
            tooltipPlus: 'Nouvelle créance',
            onPlus: () => _ouvrirCreance(context, onEnregistre: _refresh),
          ),
          Expanded(
            child: FutureBuilder<List<Creance>>(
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
                final toutes = snapshot.data ?? [];
                if (toutes.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _rienRegistre(
                        message: 'Aucune créance enregistrée',
                        actionLabel: 'Nouvelle créance',
                        onAction:
                            () =>
                                _ouvrirCreance(context, onEnregistre: _refresh),
                      ),
                      const _ResponsableRegistre(),
                    ],
                  );
                }
                final enCours = toutes.where((d) => !d.estSoldee).length;
                final affichees =
                    toutes.where((d) {
                        if (_filtre == 'en_cours' && d.estSoldee) return false;
                        if (_filtre == 'soldees' && !d.estSoldee) return false;
                        return _correspondRegistre(
                          _requete,
                          '${d.libelle} ${d.statutLibelle} ${d.echeanceAffichee}',
                        );
                      }).toList()
                      ..sort((a, b) {
                        if (a.estSoldee != b.estSoldee) {
                          return a.estSoldee ? 1 : -1;
                        }
                        final ea = a.echeance ?? '9999';
                        final eb = b.echeance ?? '9999';
                        return ea.compareTo(eb);
                      });
                final total = affichees
                    .where((d) => !d.estSoldee)
                    .fold<int>(0, (t, d) => t + d.montant);
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _PucesRegistre(
                        valeur: _filtre,
                        onChanged: (v) => setState(() => _filtre = v),
                        options: [
                          ('toutes', 'Toutes', toutes.length),
                          ('en_cours', 'En cours', enCours),
                          ('soldees', 'Soldées', toutes.length - enCours),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ChiffresRegistre(
                        nombre: affichees.length,
                        totalLibelle: 'Total en cours',
                        total: formatMontant(total, devise),
                      ),
                      const SizedBox(height: 10),
                      if (affichees.isEmpty) ...[
                        _rienRegistre(),
                        const _ResponsableRegistre(),
                      ] else
                        _groupeRegistre([
                          for (final (i, d) in affichees.indexed)
                            _LigneRegistre(
                              separateur: i < affichees.length - 1,
                              titre: d.libelle,
                              sousTitre:
                                  '${d.echeanceAffichee}, ${d.statutLibelle}',
                              valeur: formatMontant(d.montant, devise),
                              onModifier:
                                  () => _ouvrirCreance(
                                    context,
                                    creance: d,
                                    onEnregistre: _refresh,
                                  ),
                              onSupprimer: () => _supprimer(d),
                            ),
                        ]),
                      const _ResponsableRegistre(),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialogue « Nouvelle note annexe » (ou modification) : titre,
/// contenu, exercice.
Future<void> _ouvrirNoteAnnexe(
  BuildContext context, {
  NoteAnnexe? note,
  VoidCallback? onEnregistre,
}) async {
  final api = context.read<AppState>().api;
  final titreController = TextEditingController(text: note?.titre ?? '');
  final contenuController = TextEditingController(text: note?.contenu ?? '');
  final exerciceController = TextEditingController(
    text: (note?.exercice ?? DateTime.now().year).toString(),
  );
  await showCreateDialog(
    context: context,
    title: note == null ? 'Nouvelle note annexe' : 'Modifier la note',
    saveLabel: note == null ? 'Créer la note' : 'Enregistrer',
    fields: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: titreController,
        label: 'Titre *',
        aide: 'Ex. Méthode comptable',
      ),
      dialogTextField(
        controller: contenuController,
        label: 'Contenu *',
        aide: 'Ce que la note explique, en une phrase ou plus.',
        maxLines: 5,
      ),
      dialogTextField(
        controller: exerciceController,
        label: 'Exercice *',
        aide: 'Ex. ${DateTime.now().year}',
        keyboardType: TextInputType.number,
      ),
    ],
    isValid: () {
      final exercice = _entier(exerciceController.text);
      return titreController.text.trim().length >= 2 &&
          contenuController.text.trim().isNotEmpty &&
          exercice != null &&
          exercice >= 2000 &&
          exercice <= 2100;
    },
    messageInvalide:
        'Entrez un titre (2 lettres au minimum), un contenu et un exercice entre 2000 et 2100.',
    onSave: () async {
      try {
        final exercice = _entier(exerciceController.text)!;
        if (note == null) {
          await api.createNoteAnnexe(
            titre: titreController.text.trim(),
            contenu: contenuController.text.trim(),
            exercice: exercice,
          );
          if (context.mounted) showSuccess(context, 'Note créée.');
        } else {
          await api.updateNoteAnnexe(
            note.id,
            titre: titreController.text.trim(),
            contenu: contenuController.text.trim(),
            exercice: exercice,
          );
          if (context.mounted) showSuccess(context, 'Note mise à jour.');
        }
        onEnregistre?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

class _OngletNotesAnnexes extends StatefulWidget {
  const _OngletNotesAnnexes();

  @override
  State<_OngletNotesAnnexes> createState() => _OngletNotesAnnexesState();
}

class _OngletNotesAnnexesState extends State<_OngletNotesAnnexes> {
  late Future<List<NoteAnnexe>> _future;
  final _rechercheController = TextEditingController();
  String _requete = '';
  String _filtre = 'toutes';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getNotesAnnexes();
    });
  }

  Future<void> _supprimer(NoteAnnexe note) async {
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement la note « ${note.titre} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteNoteAnnexe(note.id);
      if (mounted) showSuccess(context, 'Note supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: PaletteEsc.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EnteteRegistre(
            controller: _rechercheController,
            libelle: 'Rechercher une note annexe',
            onChanged: (v) => setState(() => _requete = v),
            tooltipPlus: 'Nouvelle note annexe',
            onPlus: () => _ouvrirNoteAnnexe(context, onEnregistre: _refresh),
          ),
          Expanded(
            child: FutureBuilder<List<NoteAnnexe>>(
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
                final toutes = snapshot.data ?? [];
                if (toutes.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _rienRegistre(
                        message: 'Aucune note annexe rédigée',
                        actionLabel: 'Nouvelle note annexe',
                        onAction:
                            () => _ouvrirNoteAnnexe(
                              context,
                              onEnregistre: _refresh,
                            ),
                      ),
                      const _ResponsableRegistre(),
                    ],
                  );
                }
                final exercices =
                    toutes.map((n) => n.exercice).toSet().toList()
                      ..sort((a, b) => b.compareTo(a));
                final affichees =
                    toutes.where((n) {
                        if (_filtre != 'toutes' && '${n.exercice}' != _filtre) {
                          return false;
                        }
                        return _correspondRegistre(
                          _requete,
                          '${n.titre} ${n.contenu} ${n.exercice}',
                        );
                      }).toList()
                      ..sort((a, b) => b.exercice.compareTo(a.exercice));
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                    children: [
                      _PucesRegistre(
                        valeur: _filtre,
                        onChanged: (v) => setState(() => _filtre = v),
                        options: [
                          ('toutes', 'Toutes', toutes.length),
                          for (final e in exercices)
                            (
                              '$e',
                              '$e',
                              toutes.where((n) => n.exercice == e).length,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ChiffresRegistre(
                        nombre: affichees.length,
                        totalLibelle: 'Exercices',
                        total: '${exercices.length}',
                      ),
                      const SizedBox(height: 10),
                      if (affichees.isEmpty) ...[
                        _rienRegistre(),
                        const _ResponsableRegistre(),
                      ] else
                        _groupeRegistre([
                          for (final (i, note) in affichees.indexed)
                            _LigneRegistre(
                              separateur: i < affichees.length - 1,
                              titre: note.titre,
                              sousTitre: note.contenu,
                              valeur: '${note.exercice}',
                              onModifier:
                                  () => _ouvrirNoteAnnexe(
                                    context,
                                    note: note,
                                    onEnregistre: _refresh,
                                  ),
                              onSupprimer: () => _supprimer(note),
                            ),
                        ]),
                      const _ResponsableRegistre(),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
