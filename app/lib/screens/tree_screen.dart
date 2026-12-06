import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import 'package:provider/provider.dart';

import '../models/church.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';

/// Demande la création d’une annexe : dialogue (nom, ville,
/// téléphone, e-mail), appel API, message de succès. Renvoie vrai
/// si une annexe a été créée. Un seul flux de création, partagé par
/// le + de l’AppBar de Mes annexes (maquette 6 déc. 2026) : le gros
/// bouton pleine largeur sous Mon réseau a disparu. L’appelant
/// rafraîchit son affichage quand vrai est renvoyé.
Future<bool> demanderCreationAnnexe(BuildContext context) async {
  final nameController = TextEditingController();
  final cityController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final created = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Créer une annexe', style: TextStyle(fontSize: 17)),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tranche Formulaires (21 nov. 2026) : mention des
              // champs obligatoires, aides concrètes et messages
              // d'erreur précis — pas « Nom requis. ».
              const Text(
                '(*) Champs obligatoires',
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Nom de l’église *',
                  helperText: 'Ex. Église Annexe de Bouaké',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 2)
                        ? 'Entrez le nom de l’église '
                            '(2 lettres au minimum).'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: cityController,
                decoration: const InputDecoration(
                  labelText: 'Ville *',
                  helperText: 'Ex. Bouaké',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 2)
                        ? 'Entrez la ville (2 lettres au minimum).'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone *',
                  helperText: 'Ex. 07 07 07 07 07',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().length < 8)
                    ? 'Entrez un téléphone valide '
                        '(8 chiffres au minimum).'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail (facultatif)',
                  helperText: 'Ex. contact@eglise.ci',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Code de l’église — Généré automatiquement à la création',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
        ),
        FilledButton(
          onPressed: () {
            if (!formKey.currentState!.validate()) return;
            Navigator.of(context).pop(true);
          },
          child: const Text('Créer', style: TextStyle(fontSize: 13.5)),
        ),
      ],
    ),
  );
  if (created != true || !context.mounted) return false;
  try {
    await context.read<AppState>().api.createSubChurch(
          name: nameController.text.trim(),
          city: cityController.text.trim(),
          phone: phoneController.text.trim(),
          email: emailController.text.trim().isEmpty
              ? null
              : emailController.text.trim(),
        );
    if (!context.mounted) return false;
    showSuccess(context, 'Annexe créée.');
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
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
        final reseauVide = result.arbre.totalEglises <= 1 &&
            result.arbre.children.isEmpty &&
            result.demandesRattachement.isEmpty;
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
            if (reseauVide && !result.arbre.isMere) ...[
              const SizedBox(height: 16),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Une annexe ne peut pas avoir d’annexe.',
                  ),
                ),
              ),
            ],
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
          style: widget.isRoot
              ? const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 13.5)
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
            icon: _saving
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
            onPressed: _saving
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
        Text(pluriel(widget.node.membresActifs, 'membre'), style: const TextStyle(fontSize: 11.5)),
        // Flèche de dépliage : le trailing remplace celle par défaut
        // de l'ExpansionTile, il faut la remettre à côté du compteur.
        if (widget.node.children.isNotEmpty)
          Icon(_ouvert
              ? Icons.keyboard_arrow_up
              : Icons.keyboard_arrow_down),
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
    final Widget leading = node.isMere
        ? Icon(
            Icons.church,
            color: Theme.of(context).colorScheme.primary,
          )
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
      children: node.children
          .map((child) => _TreeNodeTile(
                node: child,
                onRenamed: widget.onRenamed,
              ))
          .toList(),
    );
  }
}
