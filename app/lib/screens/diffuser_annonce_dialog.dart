import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../models/announcement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';

/// Publier, maquette exacte. Titre, Message, Destinataires,
/// Annonces récentes. Aucune écriture explicative.
/// Même écran mère et tutelle.
Future<void> diffuserAnnonce(BuildContext context) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => const PublierScreen()),
  );
}

class PublierScreen extends StatefulWidget {
  const PublierScreen({super.key});

  @override
  State<PublierScreen> createState() => _PublierScreenState();
}

class _PublierScreenState extends State<PublierScreen> {
  final _titre = TextEditingController();
  final _message = TextEditingController();
  bool _structure = false;
  bool _envoi = false;
  String? _erreur;
  late Future<List<Announcement>> _annonces;

  @override
  void initState() {
    super.initState();
    _annonces = context.read<AppState>().api.getAnnonces();
  }

  @override
  void dispose() {
    _titre.dispose();
    _message.dispose();
    super.dispose();
  }

  void _recharger() {
    setState(() {
      _annonces = context.read<AppState>().api.getAnnonces();
    });
  }

  Future<void> _publier() async {
    if (_titre.text.trim().length < 2 || _message.text.trim().length < 2) {
      setState(() => _erreur = 'Titre et message requis.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await context.read<AppState>().api.createAnnonce(
        title: _titre.text.trim(),
        body: _message.text.trim(),
        broadcast: _structure,
      );
      if (!mounted) return;
      _titre.clear();
      _message.clear();
      showSuccess(context, 'Annonce publiée.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _supprimer(Announcement annonce) async {
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement l’annonce « ${annonce.title} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteAnnonce(annonce.id);
      if (!mounted) return;
      showSuccess(context, 'Annonce supprimée.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  InputDecoration _decoration() {
    OutlineInputBorder bordure(Color couleur, [double largeur = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: couleur, width: largeur),
        );
    return InputDecoration(
      filled: true,
      fillColor: PaletteEsc.blanc,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: bordure(PaletteEsc.ligne),
      enabledBorder: bordure(PaletteEsc.ligne),
      focusedBorder: bordure(PaletteEsc.bleu, 1.5),
    );
  }

  Widget _champ(String libelle, TextEditingController controleur, int lignes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            libelle,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ),
        TextField(
          controller: controleur,
          maxLines: lignes,
          textInputAction:
              lignes == 1 ? TextInputAction.next : TextInputAction.newline,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texte,
          ),
          decoration: _decoration(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final churchId = context.watch<AppState>().church?.id;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: const AppBarMaquette(title: Text('Publier')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
            children: [
              _champ('Titre', _titre, 1),
              const SizedBox(height: 14),
              _champ('Message', _message, 4),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                  'Destinataires',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
              SegmentsMaquette(
                libelles: const ['Mon église', 'Toute la structure'],
                index: _structure ? 1 : 0,
                onChanged: (i) => setState(() => _structure = i == 1),
              ),
              if (_erreur != null) ...[
                const SizedBox(height: 12),
                Text(
                  _erreur!,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PaletteEsc.rouge,
                  ),
                ),
              ],
              const TitreSectionMaquette(titre: 'Annonces récentes'),
              FutureBuilder<List<Announcement>>(
                future: _annonces,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const AppLoading();
                  }
                  if (snapshot.hasError) {
                    return AppError(
                      message: snapshot.error.toString(),
                      onRetry: _recharger,
                    );
                  }
                  final annonces = List<Announcement>.of(
                    snapshot.data ?? const [],
                  )..sort((a, b) {
                    final da = a.createdAt;
                    final db = b.createdAt;
                    if (da == null && db == null) return 0;
                    if (da == null) return 1;
                    if (db == null) return -1;
                    return db.compareTo(da);
                  });
                  if (annonces.isEmpty) {
                    return const EtatVideMaquette(
                      message: 'Aucune annonce publiée.',
                    );
                  }
                  final recentes = annonces.take(10).toList();
                  return ListeMaquette(
                    bas: 0,
                    enfants: [
                      for (var i = 0; i < recentes.length; i++)
                        LigneMaquette(
                          icone:
                              recentes[i].broadcast ? 'radio' : 'megaphone',
                          titre: recentes[i].title,
                          sousTitre: [
                            recentes[i].body,
                            if ((recentes[i].egliseNom ?? '').isNotEmpty)
                              recentes[i].egliseNom!,
                            formatDateTime(recentes[i].createdAt),
                            recentes[i].broadcast
                                ? 'Toute la structure'
                                : 'Mon église',
                          ].join(' · '),
                          separateur: i < recentes.length - 1,
                          fin:
                              recentes[i].churchId == churchId
                                  ? IconButton(
                                    tooltip: 'Supprimer',
                                    onPressed:
                                        () => _supprimer(recentes[i]),
                                    icon: const IconeLucide(
                                      nom: 'trash-2',
                                      taille: 20,
                                      couleur: PaletteEsc.rouge,
                                    ),
                                  )
                                  : null,
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
          Positioned(
            right: 15,
            bottom: MediaQuery.of(context).padding.bottom + 16,
            child: BoutonFlottantMaquette(
              tooltip: 'Publier',
              icone: 'send',
              onPressed: _envoi ? null : _publier,
            ),
          ),
        ],
        ),
      ),
    );
  }
}
