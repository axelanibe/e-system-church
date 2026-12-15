import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/finances.dart';
import '../state/app_state.dart';
import '../config/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Nouvelle dépense (maquette, écran 24) : seule voie de saisie d'une
/// dépense, depuis la ligne « Dépenses » de Finances.
///
/// Référence : générée automatiquement par le serveur (DEP-AAAA-NNNN),
/// jamais inventée côté application : aucun numéro n'est affiché avant
/// l'enregistrement. Justificatif : photo ou fichier choisi sur
/// l'appareil, jamais une URL à coller ; le serveur n'a pas de support
/// multipart, seul le nom du fichier est enregistré comme référence du
/// justificatif.
class NouvelleDepenseScreen extends StatefulWidget {
  const NouvelleDepenseScreen({super.key});

  @override
  State<NouvelleDepenseScreen> createState() => _NouvelleDepenseScreenState();
}

class _NouvelleDepenseScreenState extends State<NouvelleDepenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _montantController = TextEditingController();
  final _descriptionController = TextEditingController();
  late Future<List<PosteBudgetaire>> _postesFuture;
  String? _posteId;
  String? _nomJustificatif;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _postesFuture = context.read<AppState>().api.getPostesBudgetaires();
  }

  @override
  void dispose() {
    _montantController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _choisirJustificatif() async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.isEmpty) return;
    setState(() => _nomJustificatif = result.files.single.name);
  }

  Future<void> _submit() async {
    if (_posteId == null) {
      setState(() => _error = 'Choisissez une catégorie.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final montant = int.tryParse(_montantController.text.trim());
    if (montant == null || montant <= 0) {
      setState(() => _error = 'Montant invalide.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final creee = await context.read<AppState>().api.creerDepenseComplete(
        posteId: _posteId,
        montantFcfa: montant,
        motif: _descriptionController.text.trim(),
        justificatifRef: _nomJustificatif,
      );
      if (!mounted) return;
      showSuccess(
        context,
        'Dépense enregistrée (${creee.reference ?? 'sans référence'}).',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: PaletteEsc.blanc,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PaletteEsc.bleu, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final devise = context.watch<AppState>().devise;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Nouvelle dépense')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: FutureBuilder<List<PosteBudgetaire>>(
              future: _postesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoading();
                }
                if (snapshot.hasError) {
                  return AppError(
                    message: snapshot.error.toString(),
                    onRetry:
                        () => setState(
                          () =>
                              _postesFuture =
                                  context
                                      .read<AppState>()
                                      .api
                                      .getPostesBudgetaires(),
                        ),
                  );
                }
                final postes = snapshot.data!;
                return Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: PaletteEsc.blanc,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Référence',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              'Automatique',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (postes.isEmpty)
                        const EtatVideMaquette(message: 'Aucun poste')
                      else
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _posteId,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color: PaletteEsc.texte,
                          ),
                          decoration: _decoration('Catégorie'),
                          hint: const Text('Choisir'),
                          validator:
                              (v) =>
                                  v == null
                                      ? 'Choisissez une catégorie.'
                                      : null,
                          items: [
                            for (final p in postes)
                              DropdownMenuItem(value: p.id, child: Text(p.nom)),
                          ],
                          onChanged: (v) => setState(() => _posteId = v),
                        ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _montantController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 16),
                        decoration: _decoration('Montant ($devise)'),
                        validator: (v) {
                          final amount = int.tryParse(v?.trim() ?? '');
                          if (amount == null || amount <= 0) {
                            return 'Montant invalide.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _descriptionController,
                        maxLines: 2,
                        style: const TextStyle(fontSize: 16),
                        decoration: _decoration('Description'),
                      ),
                      const SizedBox(height: 12),
                      Material(
                        color: PaletteEsc.blanc,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _choisirJustificatif,
                          child: SizedBox(
                            height: 56,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.attach_file_outlined,
                                    size: 22,
                                    color: PaletteEsc.bleu,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _nomJustificatif ?? 'Justificatif',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 16),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(color: PaletteEsc.rouge),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: BoutonPrincipalBas(
        label: _loading ? 'Enregistrement' : 'Enregistrer',
        onPressed: _loading ? null : _submit,
      ),
    );
  }
}
