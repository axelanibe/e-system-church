part of 'bureau_app.dart';

/// Lot 5, synchronisation complète dans Paramètres.
/// Même écran mère et tutelle, accès seuls différents.
class _PageSynchroLot5 extends StatefulWidget {
  const _PageSynchroLot5({
    required this.source,
    required this.donnees,
    required this.entete,
    required this.panneau,
    required this.recharger,
  });

  final BureauSourceLot5 source;
  final BureauDonnees donnees;
  final Widget entete;
  final Widget Function(String, {required Widget enfant}) panneau;
  final Future<void> Function() recharger;

  @override
  State<_PageSynchroLot5> createState() => _PageSynchroLot5State();
}

class _PageSynchroLot5State extends State<_PageSynchroLot5> {
  BureauEtatSynchro _etat = const BureauEtatSynchro();
  bool _charge = true;
  bool _occupe = false;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final etat = await widget.source.etatSynchro(context.read<AppState>());
    if (!mounted) return;
    setState(() {
      _etat = etat;
      _charge = false;
    });
  }

  Future<void> _action(Future<void> Function() geste, String message) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    try {
      await geste();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      await _lire();
      await widget.recharger();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  String _date(DateTime d) {
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${deux(d.day)}/${deux(d.month)}/${d.year} '
        '${deux(d.hour)}:${deux(d.minute)}';
  }

  String _dateLisible(String brut) {
    final d = DateTime.tryParse(brut);
    return d == null ? brut : _date(d);
  }

  String _valeurLisible(String v) {
    if (RegExp(r'^[0-9a-f]{12,}$').hasMatch(v)) {
      return 'Protégée et vérifiée';
    }
    return switch (v) {
      'present' => 'Présent',
      'absent' => 'Absent',
      'excuse' => 'Excusé',
      'especes' => 'Espèces',
      _ => v,
    };
  }

  String _texteLisible(String v) => v
      .replaceAll('especes', 'espèces')
      .replaceAll('present', 'présent')
      .replaceAll('excuse', 'excusé');

  String _avantApres(BureauHistorique h) {
    final avant = _valeurLisible(h.avant);
    final apres = _valeurLisible(h.apres);
    if (avant.isEmpty) return apres;
    if (apres.isEmpty) return avant;
    return '$avant → $apres';
  }

  Widget _chiffre(String valeur, String libelle, Color couleur) => Expanded(
    child: Container(
      height: 76,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BureauCouleurs.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            valeur,
            maxLines: 1,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: couleur,
            ),
          ),
          Text(
            libelle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
          ),
        ],
      ),
    ),
  );

  Widget _ligneAction(BureauActionSynchro a) {
    final conflit = a.etat == BureauEtatAction.conflit;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: BureauCouleurs.bordure)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            conflit ? Icons.warning_amber_rounded : Icons.schedule_send_rounded,
            size: 20,
            color: conflit ? BureauCouleurs.rouge : BureauCouleurs.bleuFonce,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.libelle,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${_date(a.creeeLe)} · ${a.auteur} · '
                  '${conflit ? 'Conflit à résoudre' : 'En attente d\'envoi'}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: BureauCouleurs.attenue,
                  ),
                ),
                if (a.avant.isNotEmpty)
                  Text('Avant : ${_texteLisible(a.avant)}', maxLines: 2),
                if (a.apres.isNotEmpty)
                  Text('Local : ${_texteLisible(a.apres)}', maxLines: 2),
                if (a.serveur.isNotEmpty)
                  Text(
                    'Serveur : ${_texteLisible(a.serveur)}',
                    maxLines: 2,
                    style: const TextStyle(color: BureauCouleurs.rouge),
                  ),
                if (a.motif.isNotEmpty) Text('Motif : ${a.motif}'),
                if (!conflit && a.erreur != null)
                  Text(
                    a.erreur!,
                    style: const TextStyle(color: BureauCouleurs.rouge),
                  ),
              ],
            ),
          ),
          if (conflit) ...[
            OutlinedButton(
              onPressed:
                  _occupe
                      ? null
                      : () => _action(
                        () => widget.source.resoudreConflit(
                          context.read<AppState>(),
                          a.cleClient,
                          garderLocal: false,
                        ),
                        'Version serveur gardée.',
                      ),
              style: OutlinedButton.styleFrom(
                foregroundColor: BureauCouleurs.bleuFonce,
                side: const BorderSide(color: BureauCouleurs.bordure),
              ),
              child: const Text('Garder serveur'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed:
                  _occupe
                      ? null
                      : () => _action(
                        () => widget.source.resoudreConflit(
                          context.read<AppState>(),
                          a.cleClient,
                          garderLocal: true,
                        ),
                        'Version locale envoyée.',
                      ),
              style: FilledButton.styleFrom(
                backgroundColor: BureauCouleurs.bleu,
                foregroundColor: Colors.white,
              ),
              child: const Text('Garder local'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    final sauvegarde = _etat.sauvegardes.firstOrNull;
    // Panneaux resserrés sur le contenu, aucun grand vide bas.
    final hauteurFile =
        _charge || _etat.actions.isEmpty
            ? 150.0
            : (47.0 +
                    _etat.actions.fold<double>(
                      0,
                      (t, a) =>
                          t + (a.etat == BureauEtatAction.conflit ? 136 : 82),
                    ))
                .clamp(150.0, 470.0);
    final hauteurHistorique =
        _etat.historique.isEmpty
            ? 130.0
            : (47.0 + _etat.historique.length * 66.0).clamp(130.0, 330.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.entete,
        const SizedBox(height: 12),
        Row(
          children: [
            _chiffre(
              _etat.libelleEtat,
              widget.donnees.horsLigne ? 'Hors ligne, données locales' : 'État',
              _etat.conflits > 0 ? BureauCouleurs.rouge : BureauCouleurs.vert,
            ),
            const SizedBox(width: 12),
            _chiffre(
              '${_etat.enAttente}',
              'En attente envoi',
              BureauCouleurs.bleuFonce,
            ),
            const SizedBox(width: 12),
            _chiffre(
              '${_etat.conflits}',
              'Conflits à résoudre',
              BureauCouleurs.rouge,
            ),
            const SizedBox(width: 12),
            _chiffre(
              sauvegarde == null ? 'Aucune' : _date(sauvegarde.date),
              'Dernière sauvegarde locale',
              BureauCouleurs.texte,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Flexible(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: hauteurFile,
                  child: widget.panneau(
                    'File et conflits',
                    enfant:
                        _charge
                            ? const Center(child: CircularProgressIndicator())
                            : _etat.actions.isEmpty
                            ? const Center(
                              child: Text('Aucune action en attente.'),
                            )
                            : ListView(
                              children: [
                                for (final a in _etat.actions) _ligneAction(a),
                              ],
                            ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 206,
                      child: widget.panneau(
                        'Sauvegarde locale',
                        enfant: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                sauvegarde == null
                                    ? 'Aucune sauvegarde valide.'
                                    : '${sauvegarde.automatique ? 'Automatique' : 'Manuelle'} · '
                                        '${_date(sauvegarde.date)} · '
                                        'Protégée et vérifiée',
                              ),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed:
                                    _occupe
                                        ? null
                                        : () => _action(() async {
                                          await widget.source.sauvegarderLocale(
                                            etat,
                                          );
                                        }, 'Sauvegarde locale créée.'),
                                icon: const Icon(Icons.save_rounded, size: 17),
                                style: FilledButton.styleFrom(
                                  backgroundColor: BureauCouleurs.bleu,
                                  foregroundColor: Colors.white,
                                ),
                                label: const Text('Sauvegarder maintenant'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed:
                                    _occupe || sauvegarde == null
                                        ? null
                                        : () => _action(
                                          () => widget.source.restaurerLocale(
                                            etat,
                                          ),
                                          'Sauvegarde locale restaurée.',
                                        ),
                                icon: const Icon(
                                  Icons.restore_rounded,
                                  size: 17,
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: BureauCouleurs.bleuFonce,
                                  side: const BorderSide(
                                    color: BureauCouleurs.bordure,
                                  ),
                                ),
                                label: const Text('Restaurer la dernière'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: hauteurHistorique,
                      child: widget.panneau(
                        'Historique',
                        enfant:
                            _etat.historique.isEmpty
                                ? const Center(
                                  child: Text('Aucun historique local.'),
                                )
                                : ListView.builder(
                                  itemCount: _etat.historique.length,
                                  itemBuilder: (_, i) {
                                    final h = _etat.historique[i];
                                    return ListTile(
                                      dense: true,
                                      title: Text(
                                        h.action,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${h.cible} · ${h.auteur}\n'
                                        '${_avantApres(h)}'
                                        '${h.motif.isEmpty ? '' : ' · ${h.motif}'}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: Text(
                                        _dateLisible(h.date),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    );
                                  },
                                ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
