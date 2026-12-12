import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';

/// Message à mon église (tranche P1) : fil privé façon Messenger avec
/// l'église mère ou la tutelle, dans l'application, pas par e-mail.
/// Le fidèle écrit, l'église répond depuis son espace.
class MessagesFideleScreen extends StatefulWidget {
  const MessagesFideleScreen({super.key});

  @override
  State<MessagesFideleScreen> createState() => _MessagesFideleScreenState();
}

class _MessagesFideleScreenState extends State<MessagesFideleScreen> {
  late Future<FilMessages> _future;
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  bool _envoi = false;

  /// Suggestions rapides sous le message d'accueil : elles
  /// remplissent le compositeur, rien n'est envoyé sans le fidèle.
  static const _suggestions = [
    'Demander une attestation',
    'Question cotisations',
    'Sujet de prière',
  ];

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<FilMessages> _charger() =>
      context.read<AppState>().api.getMesMessages();

  void _refresh() => setState(() => _future = _charger());

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _defilerBas() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _envoyer() async {
    final texte = _controller.text.trim();
    if (texte.isEmpty) return;
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.envoyerMessageFidele(corps: texte);
      _controller.clear();
      if (mounted) {
        _refresh();
        _defilerBas();
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FilMessages>(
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
        final fil = snapshot.data!;
        final messages = fil.messages;
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: PaletteEsc.boutonSecondaire,
                    child: IconeLucide(
                      nom: 'church',
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NomUneLigne(
                          texte: fil.destinataireNom ?? 'Mon église',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Message privé à son église ; les réponses se '
                          'lisent dans l’application.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'Privé',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child:
                  messages.isEmpty
                      ? ListView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.8,
                              ),
                              decoration: BoxDecoration(
                                color: PaletteEsc.surface,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Text(
                                'Bonjour, bienvenue dans votre espace. '
                                'Écrivez ici au secrétariat de votre église : '
                                'attestations, questions sur les cotisations, '
                                'sujets de prière. Les réponses se lisent dans '
                                'l’application.',
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final s in _suggestions)
                                ActionChip(
                                  label: Text(s),
                                  onPressed: () {
                                    _controller.text = s;
                                    _controller
                                        .selection = TextSelection.fromPosition(
                                      TextPosition(offset: s.length),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ],
                      )
                      : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                        itemCount: messages.length,
                        itemBuilder: (context, i) {
                          final m = messages[i];
                          final moi = m.deMoi;
                          return Align(
                            alignment:
                                moi
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.75,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    moi
                                        ? PaletteEsc.boutonSecondaire
                                        : PaletteEsc.surface,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.corps,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      color: PaletteEsc.texte,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatDateTime(m.createdAt),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall?.copyWith(
                                      color: PaletteEsc.texteSecondaire,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      decoration: InputDecoration(
                        hintText: 'Écrire un message',
                        filled: true,
                        fillColor: PaletteEsc.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      maxLines: 4,
                      minLines: 1,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _envoyer(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: FilledButton(
                      onPressed: _envoi ? null : _envoyer,
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                        backgroundColor: PaletteEsc.bleu,
                        foregroundColor: PaletteEsc.blanc,
                      ),
                      child:
                          _envoi
                              ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: PaletteEsc.blanc,
                                ),
                              )
                              : const IconeLucide(nom: 'send'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
