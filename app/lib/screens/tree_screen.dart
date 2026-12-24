import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import 'package:provider/provider.dart';

import '../maquette/creation_maquette.dart';
import '../maquette/tokens.dart';
import '../models/church.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/code_copiable_esc.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';

/// Création d’une annexe, écran maquette exacte.
/// Retour en mot, champs ChampEsc, coche flottante pour créer.
/// Après création, codes de l’annexe copiables et partageables.
/// Renvoie vrai si une annexe a été créée, l’appelant rafraîchit.
Future<bool> demanderCreationAnnexe(BuildContext context) async {
  final organisation = context.read<AppState>().church?.organisation;
  final nameController = TextEditingController();
  final cityController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  Church? creee;

  bool estValide() =>
      nameController.text.trim().length >= 2 &&
      cityController.text.trim().length >= 2 &&
      phoneController.text.trim().length >= 8 &&
      (emailController.text.trim().isEmpty ||
          emailController.text.contains('@'));

  await ouvrirCreationMaquette(
    context: context,
    titre: organisation?.libelleCreationSatellite ?? 'Créer une annexe',
    libelleEnregistrer: organisation?.libelleCreerSatellite ?? 'Créer l’annexe',
    fermerApresEnregistrement: false,
    estValide: estValide,
    messageInvalide:
        'Nom, ville et téléphone obligatoires. E-mail valide si renseigné.',
    champs: [
      ChampEsc(
        controller: nameController,
        libelle: organisation?.libelleNomSatellite ?? 'Nom de l’église *',
        aide:
            organisation?.estEglise ?? true
                ? 'Ex. Église Annexe de Bouaké'
                : 'Ex. Satellite de Bouaké',
        capitalisation: TextCapitalization.words,
        action: TextInputAction.next,
      ),
      const SizedBox(height: 14),
      ChampEsc(
        controller: cityController,
        libelle: 'Ville *',
        aide: 'Ex. Bouaké',
        capitalisation: TextCapitalization.words,
        action: TextInputAction.next,
      ),
      const SizedBox(height: 14),
      ChampEsc(
        controller: phoneController,
        libelle: 'Téléphone *',
        aide: 'Ex. 07 07 07 07 07',
        clavier: TextInputType.phone,
        action: TextInputAction.next,
      ),
      const SizedBox(height: 14),
      ChampEsc(
        controller: emailController,
        libelle: 'E-mail, facultatif',
        aide: 'Ex. contact@eglise.ci',
        clavier: TextInputType.emailAddress,
        action: TextInputAction.done,
      ),
      const SizedBox(height: 14),
      Text(
        organisation?.estEglise ?? true
            ? 'Code de l’église généré automatiquement à la création.'
            : 'Code du satellite généré automatiquement à la création.',
        style: MaquetteTokens.texte(taille: 13, couleur: MaquetteTokens.gris),
      ),
    ],
    onEnregistrer: () async {
      try {
        creee = await context.read<AppState>().api.createSubChurch(
          name: nameController.text.trim(),
          city: cityController.text.trim(),
          phone: phoneController.text.trim(),
          email:
              emailController.text.trim().isEmpty
                  ? null
                  : emailController.text.trim(),
        );
        if (context.mounted) Navigator.of(context).pop();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );

  final annexe = creee;
  if (annexe == null || !context.mounted) return false;
  showSuccess(
    context,
    '${organisation?.libelleSatelliteCree ?? 'Annexe créée'}.',
  );
  final codeFidele = annexe.codeFidele ?? '';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MaquetteTokens.blanc,
    builder:
        (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  organisation?.libelleSatelliteCree ?? 'Annexe créée',
                  style: MaquetteTokens.texte(
                    taille: 19,
                    poids: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  annexe.name,
                  style: MaquetteTokens.texte(
                    taille: 14,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
                CodeCopiableEsc(
                  libelle:
                      organisation?.libelleCodeSatellite ?? 'Code de l’annexe',
                  code: annexe.code,
                  textePartage:
                      '${organisation?.libelleCodeSatellite ?? 'Code de l’annexe'} ${annexe.name} : ${annexe.code}',
                ),
                if (codeFidele.isNotEmpty) ...[
                  const Divider(height: 1, color: MaquetteTokens.ligne),
                  CodeCopiableEsc(
                    libelle: organisation?.libelleCodeMembre ?? 'Code fidèle',
                    code: codeFidele,
                    textePartage:
                        '${organisation?.libelleCodeMembre ?? 'Code fidèle'} ${annexe.name} : $codeFidele',
                  ),
                ],
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Fermer'),
                ),
              ],
            ),
          ),
        ),
  );
  return true;
}

/// Arborescence de mon réseau (`GET /eglises/arbre`) : vue dépliable
/// et ajout d'une annexe (admin seulement). Ancien écran « Réseau »
/// (10), fusionné dans Mes annexes (12) : il n'existe plus d'écran
/// Réseau séparé, cet arbre s'affiche directement dans Mes annexes.
/// Les demandes de rattachement se traitent dans leur écran (11),
/// pas ici : une seule entrée par fonction.
class ArbreReseau extends StatefulWidget {
  const ArbreReseau({super.key});

  @override
  State<ArbreReseau> createState() => _ArbreReseauState();
}

class _ArbreReseauState extends State<ArbreReseau> {
  late Future<TreeResult> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getTree();
  }

  Future<void> _refresh() async {
    setState(() => _future = context.read<AppState>().api.getTree());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return FutureBuilder<TreeResult>(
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
        final result = snapshot.data!;
        // Réseau vide (une seule église, aucune annexe) : la page
        // ne reste pas vide et confuse (photo 2). Une carte explique
        // ce qu'est le réseau. La création d’une annexe passe par
        // le + de l’AppBar de Mes annexes (maquette 6 déc. 2026),
        // le gros bouton pleine largeur a disparu.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Ligne de l’église mère, fond doux comme les lignes
            // d’annexe de la maquette : une ligne dans la carte
            // Mon réseau, pas une carte dans la carte. Un [Material]
            // porte le fond et la bordure : un [Container] coloré
            // autour du [ListTile] masquerait son encre et fait
            // échouer le test (ListTile dans un DecoratedBox coloré).
            Material(
              color: PaletteAdmin.surfaceDouce,
              shape: const RoundedRectangleBorder(
                side: BorderSide(color: PaletteAdmin.bordure),
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              clipBehavior: Clip.antiAlias,
              child: _TreeNodeTile(
                node: result.arbre,
                isRoot: true,
                canEdit: state.isAdmin,
                onRenamed: _refresh,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Tuile dépliable d'un nœud de l'arbre.
///
/// Modification directe, en place : le nom de l'église de la session
/// (la racine) se corrige ici même, sans passer par un autre écran.
/// L'admin touche le crayon, le nom devient un champ, il valide ou
/// annule sur place. Les autres nœuds restent en lecture seule.
class _TreeNodeTile extends StatefulWidget {
  final ChurchNode node;
  final bool isRoot;
  final bool canEdit;
  final Future<void> Function() onRenamed;

  const _TreeNodeTile({
    required this.node,
    this.isRoot = false,
    this.canEdit = false,
    required this.onRenamed,
  });

  @override
  State<_TreeNodeTile> createState() => _TreeNodeTileState();
}

class _TreeNodeTileState extends State<_TreeNodeTile> {
  bool _editing = false;
  bool _saving = false;
  // La tuile est dépliée au départ ; suit l'état de l'ExpansionTile
  // pour orienter la flèche du trailing.
  bool _ouvert = true;
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.node.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.length < 2) {
      showApiError(context, 'Le nom doit avoir au moins 2 caractères.');
      return;
    }
    if (name == widget.node.name) {
      setState(() => _editing = false);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().api.updateProfil(
        churchId: widget.node.id,
        name: name,
      );
      if (!mounted) return;
      setState(() => _editing = false);
      showSuccess(context, 'Nom modifié.');
      await widget.onRenamed();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _title() {
    if (!_editing) {
      // Nom au complet sur une ligne (correction web27) : la police
      // se réduit jusqu'à ce que le nom entier tienne (FittedBox,
      // comme les lignes d'annexe). Plus de coupure.
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          widget.node.name,
          maxLines: 1,
          style:
              widget.isRoot
                  ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)
                  : const TextStyle(fontSize: 13.5),
        ),
      );
    }
    return TextField(
      controller: _nameController,
      autofocus: true,
      decoration: const InputDecoration(
        labelText: 'Nom de l’église',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      onSubmitted: (_) => _save(),
    );
  }

  Widget _trailing() {
    if (_editing) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon:
                _saving
                    ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.check, color: PaletteAdmin.violet),
            tooltip: 'Enregistrer',
            onPressed: _saving ? null : _save,
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Annuler',
            onPressed:
                _saving
                    ? null
                    : () => setState(() {
                      _editing = false;
                      _nameController.text = widget.node.name;
                    }),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          pluriel(widget.node.membresActifs, 'membre'),
          style: const TextStyle(fontSize: 11.5),
        ),
        // Flèche de dépliage : le trailing remplace celle par défaut
        // de l'ExpansionTile, il faut la remettre à côté du compteur.
        if (widget.node.children.isNotEmpty)
          Icon(_ouvert ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
        if (widget.isRoot && widget.canEdit)
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 20),
            tooltip: 'Corriger le nom',
            onPressed: () => setState(() => _editing = true),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    // Ligne d’annexe : SVG Lucide « network » (lot Mes annexes
    // rangée) ; l’église mère garde son icône actuelle, l’audit
    // complet des icônes la traitera.
    final Widget leading =
        node.isMere
            ? Icon(Icons.church, color: Theme.of(context).colorScheme.primary)
            : IconeAdmin(
              nom: 'network',
              couleur: Theme.of(context).colorScheme.primary,
            );
    // Code, ville et statut sur une seule ligne, au complet
    // (correction web27) : la police se réduit jusqu'à ce que la
    // ligne entière tienne. Plus de coupure.
    final subtitle = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        '${node.code} · ${node.city ?? ''}'
        '${widget.isRoot && node.isMere ? ' · église mère' : ''}',
        maxLines: 1,
        style: const TextStyle(fontSize: 11.5),
      ),
    );
    if (node.children.isEmpty) {
      return ListTile(
        leading: leading,
        title: _title(),
        subtitle: subtitle,
        trailing: _trailing(),
      );
    }
    return ExpansionTile(
      leading: leading,
      title: _title(),
      subtitle: subtitle,
      trailing: _trailing(),
      initiallyExpanded: true,
      onExpansionChanged: (ouvert) => setState(() => _ouvert = ouvert),
      childrenPadding: const EdgeInsets.only(left: 24),
      children:
          node.children
              .map(
                (child) =>
                    _TreeNodeTile(node: child, onRenamed: widget.onRenamed),
              )
              .toList(),
    );
  }
}
