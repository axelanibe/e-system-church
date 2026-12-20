import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/rattachement.dart';
import '../state/app_state.dart';
import 'common_widgets.dart';
import 'confirmation_tutelle.dart';
import 'vitrine_esc.dart';

/// Demande de tutelle depuis Identité du temple.
///
/// Église autonome en essai ou non. Même compte après acceptation.
/// Isolation complète avant décision de la mère.
class TutelleIdentiteEsc extends StatefulWidget {
  const TutelleIdentiteEsc({super.key});

  @override
  State<TutelleIdentiteEsc> createState() => _TutelleIdentiteEscState();
}

class _TutelleIdentiteEscState extends State<TutelleIdentiteEsc> {
  final _code = TextEditingController();
  Future<RattachementsResult>? _future;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    if (state.isAdmin) {
      _future = state.api.getRattachements();
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _rafraichir() async {
    setState(() {
      _future = context.read<AppState>().api.getRattachements();
    });
    await _future;
  }

  Future<void> _envoyer() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length < 4) {
      showApiError(context, 'Saisissez le code de tutelle.');
      return;
    }
    if (!await confirmerDemandeTutelle(context, code)) return;
    if (!mounted) return;
    setState(() => _envoi = true);
    try {
      final demande = await context.read<AppState>().api.requestRattachement(
        parentCode: code,
        codeTutelle: code.startsWith('ESC-T-') ? code : null,
      );
      if (!mounted) return;
      _code.clear();
      await _rafraichir();
      if (mounted) {
        await montrerDemandeEnvoyee(context, demande.egliseNom);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _annuler(Rattachement demande) async {
    if (!await confirmerAnnulationTutelle(context)) return;
    if (!mounted) return;
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.annulerRattachement(demande.id);
      if (!mounted) return;
      showSuccess(context, 'Demande annulée. Votre église reste autonome.');
      await _rafraichir();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _texte(String texte) => Text(
    texte,
    style: const TextStyle(
      fontFamily: 'Inter',
      fontSize: 14,
      height: 1.35,
      color: PaletteEsc.texteSecondaire,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.isAdmin) return const SizedBox.shrink();
    final eglise = state.church;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreSectionEsc(titre: 'Tutelle'),
        if (eglise?.parentChurchId != null)
          _texte(
            'Votre église est sous tutelle. '
            'Le même compte, les membres, les finances et l’historique sont gardés.',
          )
        else
          FutureBuilder<RattachementsResult>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                );
              }
              final emises = snapshot.data?.emises ?? const <Rattachement>[];
              Rattachement? enAttente;
              Rattachement? derniere;
              for (final demande in emises) {
                derniere ??= demande;
                if (demande.status == 'en_attente') {
                  enAttente = demande;
                  break;
                }
              }
              if (enAttente != null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _texte(
                      'Demande en attente vers ${enAttente.egliseNom}. '
                      'La mère ne voit ni vos membres, ni vos finances, '
                      'ni votre historique avant acceptation.',
                    ),
                    const SizedBox(height: 8),
                    _texte(enAttente.transfertResume),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _envoi ? null : () => _annuler(enAttente!),
                      child: const Text('Annuler la demande'),
                    ),
                  ],
                );
              }
              if (eglise?.aDesAnnexes == true) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _texte('Église autonome.'),
                  if (derniere?.status == 'refusee') ...[
                    const SizedBox(height: 8),
                    _texte(
                      'Dernière demande refusée par ${derniere!.egliseNom}. '
                      'Vos données sont intactes. Vous pouvez réessayer.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _code,
                    libelle: 'Code de tutelle ou code de l’église mère',
                    aide: 'Ex. ESC-T-AB12CD ou ESC-1234.',
                    capitalisation: TextCapitalization.characters,
                    action: TextInputAction.done,
                    onSubmitted: (_) => _envoyer(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _envoi ? null : _envoyer,
                    child: Text(_envoi ? 'Envoi…' : 'Demander la tutelle'),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}
