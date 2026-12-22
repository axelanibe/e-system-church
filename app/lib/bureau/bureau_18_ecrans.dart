part of 'bureau_app.dart';

/// Écrans bureau 18, copie exacte maquette validée.
/// Motif module, titre 25, puces périmètre connexion,
/// quatre cartes chiffres cliquables filtres, barre Nouveau
/// Exporter Imprimer, filtres recherche état compteur,
/// tableau quatre colonnes, rail 300 détail sélectionné.
/// Tiroir droit 440, autosave brouillon, retour net.
/// Données réelles API chargées, états vides propres,
/// aucun nom fictif maquette, aucune porte morte.
extension _Ecrans18 on _BureauCoquilleState {
  bool get _module18 => const {
    BureauModule.inventaire,
    BureauModule.modeCulte,
    BureauModule.pastoral,
    BureauModule.budgets,
    BureauModule.enfants,
    BureauModule.formation,
    BureauModule.predication,
    BureauModule.louange,
    BureauModule.communication,
    BureauModule.departements,
    BureauModule.patrimoine,
    BureauModule.documents,
    BureauModule.annexes,
  }.contains(_module);

  Widget _page18(AppState etat, double marge) {
    if (!accesModuleBureau(
      etat.role,
      _module,
      estTutelle: etat.church?.isMere == false,
    )) {
      return _pageVerrouille18(etat, marge, _module);
    }
    return switch (_module) {
      BureauModule.inventaire => _pageInventaire18(etat, marge),
      BureauModule.modeCulte => _pageModeCulte18(etat, marge),
      BureauModule.pastoral => _pagePastoral18(etat, marge),
      BureauModule.budgets => _pageBudgets18(etat, marge),
      BureauModule.enfants => _pageEnfants18(etat, marge),
      BureauModule.formation => _pageFormation18(etat, marge),
      BureauModule.predication => _pageRegie18(etat, marge, predication: true),
      BureauModule.louange => _pageRegie18(etat, marge, predication: false),
      BureauModule.communication => _pageCommunication18(etat, marge),
      BureauModule.patrimoine => _pagePatrimoine18(etat, marge),
      BureauModule.documents => _pageDocuments18(etat, marge),
      BureauModule.annexes => _pageAnnexes18(etat, marge),
      _ => _pageEquipes18(etat, marge),
    };
  }

  Widget _pageVerrouille18(AppState etat, double marge, BureauModule module) {
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 16, marge, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titre18(etat, module.libelle, 'Accès réservé, verrou maquette'),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: _decorationPanneau(),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_rounded,
                      size: 42,
                      color: BureauCouleurs.bleu,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      module.libelle,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Réservé ${verrouModule(module)}',
                      style: const TextStyle(color: BureauCouleurs.attenue),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => _ouvrir(BureauModule.tableauBord),
                      child: const Text('Retour tableau de bord'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _titre18(AppState etat, String titre, String sousTitre) {
    final mere = etat.church?.isMere ?? true;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: BureauCouleurs.texte,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                sousTitre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _puce18(mere ? 'Mère' : 'Tutelle', Icons.church_rounded),
        const SizedBox(width: 8),
        _puce18(
          _donnees.horsLigne ? 'Hors ligne' : 'En ligne',
          _donnees.horsLigne
              ? Icons.cloud_off_rounded
              : Icons.cloud_done_rounded,
        ),
        IconButton(
          tooltip: 'Actualiser  Ctrl R',
          visualDensity: VisualDensity.compact,
          onPressed: _charger,
          icon: const Icon(Icons.refresh_rounded, size: 19),
        ),
      ],
    );
  }

  Widget _puce18(String texte, IconData icone) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: BureauCouleurs.bordure),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 15, color: BureauCouleurs.bleu),
          const SizedBox(width: 6),
          Text(
            texte,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  /// Motif module exact maquette, réutilisé par les écrans 18.
  Widget _motif18({
    required AppState etat,
    required double marge,
    required String titre,
    required String sousTitre,
    required List<(String, String, String)> cartes,
    required List<String> colonnes,
    required List<BureauLigne> lignes,
    required String nouveauLibelle,
    required VoidCallback? onNouveau,
    List<Widget> actionsBarre = const [],
    List<(String, String)> filtresEtat = const [],
    List<(String, IconData, VoidCallback?)> Function(BureauLigne?)? railActions,
    List<(String, String)> Function(BureauLigne)? detailChamps,
  }) {
    final recherche = normaliserRecherche(_filtreModule);
    final visibles =
        lignes.where((l) {
          final texte = normaliserRecherche(
            '${l.titre} ${l.detail} ${l.valeur}',
          );
          if (recherche.isNotEmpty && !texte.contains(recherche)) {
            return false;
          }
          if (_statutFiltre.isNotEmpty &&
              !texte.contains(normaliserRecherche(_statutFiltre))) {
            return false;
          }
          return true;
        }).toList();
    final selection =
        visibles.isEmpty
            ? null
            : visibles[_selection18.clamp(0, visibles.length - 1)];
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 16, marge, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titre18(etat, titre, sousTitre),
          const SizedBox(height: 14),
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cartes.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: _carteChiffre18(cartes[i])),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    decoration: _decorationPanneau(),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 52,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                const SizedBox(width: 12),
                                if (onNouveau != null) ...[
                                  FilledButton.icon(
                                    onPressed: onNouveau,
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 16,
                                    ),
                                    label: Text(nouveauLibelle),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: BureauCouleurs.bleu,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                OutlinedButton.icon(
                                  onPressed:
                                      () => _exporterCsv18(titre, visibles),
                                  icon: const Icon(
                                    Icons.download_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Exporter'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed:
                                      () => _imprimerListe(
                                        etat,
                                        titre,
                                        colonnes,
                                        [
                                          for (final l in visibles)
                                            [l.titre, l.detail, l.valeur, ''],
                                        ],
                                      ),
                                  icon: const Icon(
                                    Icons.print_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Imprimer'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                const SizedBox(width: 24),
                                SizedBox(
                                  width: 160,
                                  height: 34,
                                  child: TextField(
                                    onChanged:
                                        (v) => _maj(() {
                                          _filtreModule = v;
                                          _selection18 = 0;
                                        }),
                                    style: const TextStyle(fontSize: 13),
                                    decoration: const InputDecoration(
                                      hintText: 'Rechercher…',
                                      prefixIcon: Icon(
                                        Icons.search_rounded,
                                        size: 17,
                                      ),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                            ),
                          ),
                        ),
                        if (actionsBarre.isNotEmpty)
                          SizedBox(
                            height: 42,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Row(
                                children: [
                                  for (final a in actionsBarre) ...[
                                    a,
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        if (filtresEtat.isNotEmpty)
                          SizedBox(
                            height: 40,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  const SizedBox(width: 12),
                                  for (final f in filtresEtat)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(
                                          f.$2,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        selected: _statutFiltre == f.$1,
                                        visualDensity: VisualDensity.compact,
                                        onSelected:
                                            (_) => _maj(() {
                                              _statutFiltre = f.$1;
                                              _selection18 = 0;
                                            }),
                                      ),
                                    ),
                                  const SizedBox(width: 12),
                                  Text(
                                    '${_nombre(visibles.length)} ligne'
                                    '${visibles.length > 1 ? 's' : ''}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: BureauCouleurs.attenue,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                              ),
                            ),
                          ),
                        const Divider(height: 1, color: BureauCouleurs.bordure),
                        Expanded(
                          child: _tableauDense(
                            colonnes: [
                              (colonnes[0], 5),
                              (colonnes[1], 5),
                              (colonnes[2], 3),
                              (colonnes[3], 2),
                            ],
                            lignes: [
                              for (final l in visibles)
                                [
                                  l.titre,
                                  l.detail,
                                  l.valeur,
                                  l.id.isEmpty ? '' : 'Ouvrir',
                                ],
                            ],
                            onLigne: (i) => _maj(() => _selection18 = i),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 300,
                  child: _railDetail18(
                    etat,
                    titre,
                    selection,
                    railActions?.call(selection) ?? const [],
                    detailChamps,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _carteChiffre18((String, String, String) carte) {
    final actif = _statutFiltre == carte.$3 && carte.$3.isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap:
            () => _maj(() {
              _statutFiltre = actif ? '' : carte.$3;
              _selection18 = 0;
            }),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: actif ? BureauCouleurs.bleuDoux : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: actif ? BureauCouleurs.bleu : BureauCouleurs.bordure,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  carte.$1,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'JetBrainsMono',
                    color: BureauCouleurs.texte,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                carte.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _railDetail18(
    AppState etat,
    String titre,
    BureauLigne? ligne,
    List<(String, IconData, VoidCallback?)> actions,
    List<(String, String)> Function(BureauLigne)? detailChamps,
  ) {
    final champs =
        ligne == null
            ? const <(String, String)>[]
            : detailChamps?.call(ligne) ??
                [
                  ('Titre', ligne.titre),
                  if (ligne.detail.isNotEmpty) ('Détail', ligne.detail),
                  if (ligne.valeur.isNotEmpty) ('État', ligne.valeur),
                  ('Périmètre', _perimetre(etat)),
                ];
    return Container(
      decoration: _decorationPanneau(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: BureauCouleurs.bleu,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ligne?.titre ?? 'Détail sélectionné',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Expanded(
            child:
                ligne == null
                    ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Aucune donnée. Créez la première entrée.',
                        style: TextStyle(color: BureauCouleurs.attenue),
                      ),
                    )
                    : ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        for (final c in champs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 92,
                                  child: Text(
                                    c.$1,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: BureauCouleurs.attenue,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    c.$2,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final a in actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton.icon(
                      onPressed: a.$3,
                      icon: Icon(a.$2, size: 16),
                      label: Text(a.$1),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        alignment: Alignment.centerLeft,
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed:
                      ligne == null ? null : () => _apercu18(titre, ligne),
                  icon: const Icon(Icons.visibility_rounded, size: 16),
                  label: const Text('Aperçu'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    alignment: Alignment.centerLeft,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _historique18(etat, titre),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('Historique audit'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    alignment: Alignment.centerLeft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _apercu18(String titre, BureauLigne ligne) async {
    await showDialog<void>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text(ligne.titre),
            content: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  if (ligne.detail.isNotEmpty) Text(ligne.detail),
                  if (ligne.valeur.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      ligne.valeur,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Retour'),
              ),
            ],
          ),
    );
  }

  Future<void> _historique18(AppState etat, String titre) async {
    List<BureauLigne> lignes = const [];
    try {
      final audit = await etat.api.getAudit();
      lignes = [
        for (final a in audit.take(30))
          BureauLigne(
            a.action,
            a.utilisateur ?? '',
            a.createdAt == null ? '' : _heureDe(a.createdAt!),
          ),
      ];
    } catch (_) {
      lignes = const [];
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text('Historique audit · $titre'),
            content: SizedBox(
              width: 560,
              height: 420,
              child:
                  lignes.isEmpty
                      ? const Text('Aucune entrée audit lisible.')
                      : ListView(
                        children: [
                          for (final l in lignes)
                            ListTile(
                              dense: true,
                              title: Text(l.titre),
                              subtitle: Text(l.detail),
                              trailing: Text(l.valeur),
                            ),
                        ],
                      ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Retour'),
              ),
            ],
          ),
    );
  }

  Future<void> _exporterCsv18(String titre, List<BureauLigne> lignes) async {
    String champ(String v) => '"${v.replaceAll('"', '""')}"';
    final csv = StringBuffer('Titre;Détail;État\n');
    for (final l in lignes) {
      csv.writeln('${champ(l.titre)};${champ(l.detail)};${champ(l.valeur)}');
    }
    await _enregistrerFichier(
      '${normaliserRecherche(titre).replaceAll(' ', '-')}.csv',
      Uint8List.fromList(utf8.encode(csv.toString())),
      'csv',
    );
  }

  static bool _action18EnCours = false;
  static String? _dernierBrouillon18;

  Future<void> _action18(Future<void> Function() geste, String message) async {
    if (_action18EnCours) return;
    _action18EnCours = true;
    try {
      await geste();
      final cle = _dernierBrouillon18;
      _dernierBrouillon18 = null;
      if (cle != null) await BureauAutosave(cle, const {}).effacer();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      await _charger();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : 'Action refusée.'),
        ),
      );
    } finally {
      _action18EnCours = false;
    }
  }

  Future<bool> _confirmer18(String titre, String texte) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text(titre),
            content: Text(texte),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Retour'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Confirmer'),
              ),
            ],
          ),
    );
    return ok == true;
  }

  /// Tiroir droit 440, champs autosave brouillon.
  /// Retour ferme sans perte, Créer ou Enregistrer valide.
  Future<bool> _tiroir18({
    required String titre,
    required String cleBrouillon,
    required List<(String, TextEditingController, bool)> champs,
    TextEditingController? champReferenceBible,
    String valider = 'Créer',
  }) async {
    _dernierBrouillon18 = cleBrouillon;
    final autosave = BureauAutosave(cleBrouillon, {
      for (var i = 0; i < champs.length; i++) 'champ$i': champs[i].$2,
    });
    await autosave.demarrer();
    if (!mounted) return false;
    final ok = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Retour',
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder:
          (dialog, _, _) => Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: Colors.white,
              child: SizedBox(
                width: 440,
                height: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 56,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                titre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(dialog, false),
                              child: const Text('Retour'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: BureauCouleurs.bordure),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(18),
                        children: [
                          for (final c in champs)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child:
                                  identical(c.$2, champReferenceBible)
                                      ? BureauChampReferenceBible(
                                        controller: c.$2,
                                        labelText: c.$1,
                                        hintText: '1 J · 1 Jean 3 V1-5',
                                      )
                                      : TextField(
                                        controller: c.$2,
                                        maxLines: c.$3 ? 5 : 1,
                                        decoration: InputDecoration(
                                          labelText: c.$1,
                                          border: const OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                            ),
                          ValueListenableBuilder<String>(
                            valueListenable: BureauAutosave.etat,
                            builder:
                                (_, valeur, _) => Text(
                                  valeur.isEmpty
                                      ? 'Brouillon autosave actif'
                                      : valeur,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: BureauCouleurs.attenue,
                                  ),
                                ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: BureauCouleurs.bordure),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: BureauCouleurs.bleu,
                          minimumSize: const Size(0, 44),
                        ),
                        child: Text(valider),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      transitionBuilder:
          (_, animation, _, enfant) => SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(animation),
            child: enfant,
          ),
    );
    // Brouillon gardé, effacement seulement après succès API
    // confirmé par l'appelant. Échec réseau, saisie reprise.
    autosave.disposer();
    return ok == true;
  }

  /// Inventaire, accès direct aux fonctionnalités du logiciel.
  /// Aucun badge ni statut de chantier dans le produit fini.
  Widget _pageInventaire18(AppState etat, double marge) {
    final visibles =
        inventaire18
            .where(
              (f) =>
                  (etat.church?.isMere != false ||
                      f.module != BureauModule.annexes) &&
                  (_filtreModule.isEmpty ||
                      normaliserRecherche(
                        '${f.titre} ${f.detail}',
                      ).contains(normaliserRecherche(_filtreModule))),
            )
            .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 16, marge, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titre18(
            etat,
            'Inventaire',
            'Fonctionnalités du logiciel, accès direct',
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 260,
              height: 36,
              child: TextField(
                onChanged: (v) => _maj(() => _filtreModule = v),
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Rechercher…',
                  prefixIcon: Icon(Icons.search_rounded, size: 17),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 140,
              ),
              itemCount: visibles.length,
              itemBuilder: (_, i) {
                final f = visibles[i];
                final verrou =
                    !accesModuleBureau(
                      etat.role,
                      f.module,
                      estTutelle: etat.church?.isMere == false,
                    );
                return Container(
                  decoration: _decorationPanneau(),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            f.module.icone,
                            size: 20,
                            color: BureauCouleurs.bleu,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              f.titre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Text(
                          f.detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: BureauCouleurs.attenue,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          if (verrou)
                            Text(
                              'Réservé ${verrouModule(f.module)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: BureauCouleurs.bleuClair,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          const Spacer(),
                          FilledButton(
                            onPressed: () => _ouvrir(f.module),
                            style: FilledButton.styleFrom(
                              backgroundColor: BureauCouleurs.bleu,
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('Ouvrir écran'),
                          ),
                        ],
                      ),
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

  /// Mode Culte, timeline dimanche, rail QR Pointer
  /// Offrande Générer rapport, cibles réelles.
  Widget _pageModeCulte18(AppState etat, double marge) {
    const etapes = <(String, String, String, BureauModule)>[
      ('07:30', 'Intercession', 'Prière avant culte', BureauModule.cultes),
      ('08:00', 'Accueil QR', 'Pointage présences', BureauModule.cultes),
      ('08:30', 'Louange', 'Programme et tonalités', BureauModule.louange),
      (
        '09:15',
        'Annonces',
        'Communication du jour',
        BureauModule.communication,
      ),
      ('09:30', 'Prédication', 'Versets et notes', BureauModule.predication),
      (
        '10:15',
        'Offrandes',
        'Comptabilité du culte',
        BureauModule.comptabilite,
      ),
      ('10:30', 'Appel', 'Visiteurs et nouveaux', BureauModule.visiteurs),
      ('11:00', 'Rapport', 'Rapport dirigeants', BureauModule.rapports),
    ];
    final cultes = _donnees.lignes[BureauModule.modeCulte] ?? const [];
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 16, marge, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titre18(
            etat,
            'Mode Culte',
            'Dimanche en un écran, présences enfants projection offrandes rapport',
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _carteChiffre18((
                    _nombre(_donnees.presencesMois),
                    'Présents ce mois',
                    '',
                  )),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _carteChiffre18((
                    _nombre(_donnees.compteurs[BureauModule.enfants] ?? 0),
                    'Enfants',
                    '',
                  )),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _carteChiffre18((
                    _nombre(_donnees.cultesMois),
                    'Cultes ce mois',
                    '',
                  )),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _carteChiffre18((
                    _nombre(_donnees.alertes),
                    'À traiter',
                    '',
                  )),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    decoration: _decorationPanneau(),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: etapes.length,
                      itemBuilder: (_, i) {
                        final e = etapes[i];
                        return InkWell(
                          onTap: () => _ouvrir(e.$4),
                          child: Container(
                            height: 58,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            color:
                                i.isOdd
                                    ? BureauCouleurs.fondDoux
                                    : Colors.white,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 58,
                                  child: Text(
                                    e.$1,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'JetBrainsMono',
                                      color: BureauCouleurs.bleuFonce,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: const BoxDecoration(
                                    color: BureauCouleurs.bleu,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        e.$2,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        e.$3,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: BureauCouleurs.attenue,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: BureauCouleurs.attenue,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 300,
                  child: Container(
                    decoration: _decorationPanneau(),
                    padding: const EdgeInsets.all(14),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Dimanche en un écran',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            cultes.isEmpty
                                ? 'Aucun culte chargé. Créez le culte du dimanche.'
                                : '${cultes.first.titre} · ${cultes.first.valeur}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: BureauCouleurs.attenue,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => _ouvrir(BureauModule.cultes),
                            icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                            label: const Text('QR Pointer'),
                            style: FilledButton.styleFrom(
                              backgroundColor: BureauCouleurs.bleu,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _ouvrir(BureauModule.enfants),
                            icon: const Icon(
                              Icons.child_care_rounded,
                              size: 17,
                            ),
                            label: const Text('Enfants'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _ouvrir(BureauModule.projection),
                            icon: const Icon(Icons.monitor_rounded, size: 17),
                            label: const Text('Projection'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed:
                                () => _ouvrir(BureauModule.centreAccueil),
                            icon: const Icon(
                              Icons.volunteer_activism_rounded,
                              size: 17,
                            ),
                            label: const Text('Centre Accueil'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed:
                                () => _ouvrir(BureauModule.projectionTablette),
                            icon: const Icon(Icons.tablet_rounded, size: 17),
                            label: const Text('Projection tablette'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _ouvrir(BureauModule.comptabilite),
                            icon: const Icon(
                              Icons.account_balance_wallet_rounded,
                              size: 17,
                            ),
                            label: const Text('Offrande'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _ouvrir(BureauModule.rapports),
                            icon: const Icon(
                              Icons.assessment_rounded,
                              size: 17,
                            ),
                            label: const Text('Générer rapport'),
                          ),
                          const SizedBox(height: 18),
                          OutlinedButton.icon(
                            onPressed:
                                _source2 == null
                                    ? null
                                    : () => _nouveauLot2(BureauModule.cultes),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Nouveau culte'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pagePastoral18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.pastoral] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Suivi pastoral',
      sousTitre: 'Absents, malades, nouveaux, relances, confidentialité',
      cartes: [
        ('${compte('Absent')}', 'Absents', 'Absent'),
        ('${compte('malade')}', 'Malades', 'malade'),
        ('${compte('Nouveau')}', 'Nouveaux', 'Nouveau'),
        ('${lignes.length}', 'Relances', ''),
      ],
      colonnes: const ['Personne', 'Situation', 'État', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouveau suivi',
      onNouveau: () => _formulairePastoral18(etat),
      filtresEtat: const [
        ('', 'Tous'),
        ('Absent', 'Absents'),
        ('malade', 'Malades'),
        ('Nouveau', 'Nouveaux'),
      ],
      railActions:
          (ligne) => [
            (
              'Assigner parrain',
              Icons.person_add_alt_1_rounded,
              ligne == null ? null : () => _assignerParrain18(etat, ligne),
            ),
            (
              'Planifier visite',
              Icons.home_rounded,
              ligne == null ? null : () => _planifierVisite18(etat, ligne),
            ),
            (
              'Relance douce',
              Icons.mail_outline_rounded,
              ligne == null ? null : () => _relanceDouce18(etat, ligne),
            ),
            (
              'Rapport',
              Icons.assessment_rounded,
              () => _ouvrir(BureauModule.rapports),
            ),
          ],
    );
  }

  Future<BureauMembre?> _choisirMembre18(String titre) async {
    if (_donnees.membresLot2.isEmpty) return null;
    return showDialog<BureauMembre>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text(titre),
            content: SizedBox(
              width: 420,
              height: 380,
              child: ListView(
                children: [
                  for (final m in _donnees.membresLot2.take(60))
                    ListTile(
                      dense: true,
                      title: Text(m.nom),
                      subtitle: Text('${m.matricule} · ${m.departement}'),
                      onTap: () => Navigator.pop(dialog, m),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Retour'),
              ),
            ],
          ),
    );
  }

  Future<void> _formulairePastoral18(AppState etat) async {
    final membre = await _choisirMembre18('Nouveau suivi, choisir membre');
    if (membre == null || !mounted) return;
    final type = TextEditingController(text: 'difficulte');
    final description = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Nouveau suivi · ${membre.nom}',
      cleBrouillon: 'pastoral_${membre.id}',
      champs: [
        ('Type, couple famille malade difficulte autre', type, false),
        ('Description', description, true),
      ],
    );
    if (!ok) return;
    await _action18(
      () => etat.api.createAccompagnement(
        memberId: membre.id,
        type: type.text.trim().isEmpty ? 'autre' : type.text.trim(),
        description: description.text.trim(),
      ),
      'Suivi pastoral créé',
    );
  }

  Future<void> _assignerParrain18(AppState etat, BureauLigne ligne) async {
    final parrain = await _choisirMembre18('Assigner parrain');
    if (parrain == null || !mounted) return;
    final membreId = ligne.id;
    await _action18(
      () => etat.api.createAccompagnement(
        memberId: membreId,
        type: 'autre',
        description: 'Parrain assigné, ${parrain.nom} (${parrain.matricule})',
      ),
      'Parrain assigné, ${parrain.nom}',
    );
  }

  Future<void> _planifierVisite18(AppState etat, BureauLigne ligne) async {
    final date = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final motif = TextEditingController();
    final lieu = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Planifier visite · ${ligne.titre}',
      cleBrouillon: 'visite_${ligne.id}',
      champs: [
        ('Date AAAA-MM-JJ', date, false),
        ('Motif', motif, false),
        ('Lieu', lieu, false),
      ],
      valider: 'Planifier',
    );
    if (!ok) return;
    await _action18(
      () => etat.api.createVisitePastorale(
        memberId: ligne.id,
        dateVisite: date.text.trim(),
        motif: motif.text.trim(),
        lieu: lieu.text.trim(),
        type: 'domicile',
      ),
      'Visite planifiée',
    );
  }

  Future<void> _relanceDouce18(AppState etat, BureauLigne ligne) async {
    final message = TextEditingController(
      text: 'Bonjour, nous pensons à vous. Au plaisir de vous revoir.',
    );
    final ok = await _tiroir18(
      titre: 'Relance douce · ${ligne.titre}',
      cleBrouillon: 'relance_${ligne.id}',
      champs: [('Message', message, true)],
      valider: 'Enregistrer relance',
    );
    if (!ok) return;
    await _action18(
      () => etat.api.createMessageInterne(
        sujet: 'Relance douce, ${ligne.titre}',
        corps: message.text.trim(),
      ),
      'Relance douce enregistrée',
    );
  }

  Widget _pagePatrimoine18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.patrimoine] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Patrimoine',
      sousTitre: 'Inventaire QR, entretien, prêts, biens église',
      cartes: [
        ('${lignes.length}', 'Biens', ''),
        ('${compte('batiment')}', 'Bâtiments', 'batiment'),
        ('${compte('equipement')}', 'Équipements', 'equipement'),
        ('${compte('vehicule')}', 'Véhicules', 'vehicule'),
      ],
      colonnes: const ['Bien', 'Catégorie', 'Inventaire QR', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouveau bien',
      onNouveau: () => _formulaireModuleAction(BureauModule.patrimoine),
      filtresEtat: const [
        ('', 'Tous'),
        ('batiment', 'Bâtiments'),
        ('equipement', 'Équipements'),
        ('vehicule', 'Véhicules'),
        ('terrain', 'Terrains'),
      ],
      railActions:
          (ligne) => [
            (
              'Inventaire QR',
              Icons.qr_code_2_rounded,
              ligne == null ? null : () => _apercu18('Patrimoine', ligne),
            ),
            (
              'Entretien',
              Icons.build_rounded,
              ligne == null ? null : () => _entretienPatrimoine18(etat, ligne),
            ),
            (
              'Prêt',
              Icons.handshake_rounded,
              ligne == null ? null : () => _pretPatrimoine18(etat, ligne),
            ),
            (
              'Supprimer',
              Icons.delete_outline_rounded,
              ligne == null
                  ? null
                  : () async {
                    if (await _confirmer18(
                      'Supprimer bien',
                      'Supprimer ${ligne.titre} du patrimoine ?',
                    )) {
                      await _action18(
                        () => etat.api.deleteBienPatrimoine(ligne.id),
                        'Bien supprimé',
                      );
                    }
                  },
            ),
          ],
    );
  }

  Future<void> _entretienPatrimoine18(AppState etat, BureauLigne ligne) async {
    final description = TextEditingController();
    final cout = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Entretien · ${ligne.titre}',
      cleBrouillon: 'entretien_${ligne.id}',
      champs: [
        ('Description *', description, true),
        ('Coût FCFA', cout, false),
      ],
      valider: 'Enregistrer',
    );
    if (!ok || description.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.createMaintenancePatrimoine(
        bienId: ligne.id,
        description: description.text.trim(),
        coutFcfa: int.tryParse(cout.text.trim()),
      ),
      'Entretien enregistré',
    );
  }

  Future<void> _pretPatrimoine18(AppState etat, BureauLigne ligne) async {
    final emprunteur = TextEditingController();
    final retour = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Prêt · ${ligne.titre}',
      cleBrouillon: 'pret_${ligne.id}',
      champs: [
        ('Emprunteur *', emprunteur, false),
        ('Retour prévu', retour, false),
      ],
      valider: 'Enregistrer prêt',
    );
    if (!ok || emprunteur.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.createMessageInterne(
        sujet: 'Prêt patrimoine, ${ligne.titre}',
        corps:
            'Bien ${ligne.titre} (${ligne.valeur}) prêté à '
            '${emprunteur.text.trim()}. Retour prévu ${retour.text.trim()}.',
      ),
      'Prêt enregistré',
    );
  }

  /// Porte unique Documents et actes. Onglets Documents,
  /// documents existants gardés, et Certificats, galerie
  /// templates, éditeur, génération, registre.
  Widget _pageDocuments18(AppState etat, double marge) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(marge, 14, marge, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.folder_rounded, size: 16),
                  label: Text('Documents'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.badge_rounded, size: 16),
                  label: Text('Certificats'),
                ),
              ],
              selected: {_ongletDocuments},
              onSelectionChanged: (v) => _maj(() => _ongletDocuments = v.first),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _ongletDocuments,
            children: [
              _pageDocumentsActes18(etat, marge),
              BureauCertificatsPage(
                etat: etat,
                marge: marge,
                membresExistants: _donnees.membresLot2,
                dateReference: _maintenant,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pageDocumentsActes18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.documents] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Documents et actes',
      sousTitre: 'Signer, archive, références, actes église',
      cartes: [
        ('${lignes.length}', 'Documents', ''),
        ('${compte('statuts')}', 'Statuts', 'statuts'),
        ('${compte('decision')}', 'Décisions', 'decision'),
        ('${compte('courrier')}', 'Courriers', 'courrier'),
      ],
      colonnes: const ['Document', 'Catégorie', 'Référence', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouveau document',
      onNouveau: () => _formulaireModuleAction(BureauModule.documents),
      filtresEtat: const [
        ('', 'Tous'),
        ('statuts', 'Statuts'),
        ('decision', 'Décisions'),
        ('courrier', 'Courriers'),
        ('modele', 'Modèles'),
      ],
      railActions:
          (ligne) => [
            (
              'Signer',
              Icons.draw_rounded,
              ligne == null ? null : () => _signerDocument18(etat, ligne),
            ),
            (
              'Archive',
              Icons.archive_rounded,
              ligne == null
                  ? null
                  : () => _apercu18('Documents et actes', ligne),
            ),
            (
              'Supprimer',
              Icons.delete_outline_rounded,
              ligne == null
                  ? null
                  : () async {
                    if (await _confirmer18(
                      'Supprimer document',
                      'Supprimer ${ligne.titre} des documents ?',
                    )) {
                      await _action18(
                        () => etat.api.deleteDocument(ligne.id),
                        'Document supprimé',
                      );
                    }
                  },
            ),
          ],
    );
  }

  Future<void> _signerDocument18(AppState etat, BureauLigne ligne) async {
    final signataire = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Signer · ${ligne.titre}',
      cleBrouillon: 'signature_${ligne.id}',
      champs: [('Signataire *', signataire, false)],
      valider: 'Demander signature',
    );
    if (!ok || signataire.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.createMessageInterne(
        sujet: 'Signature document, ${ligne.titre}',
        corps:
            'Document ${ligne.titre} (${ligne.valeur}) à signer par '
            '${signataire.text.trim()}.',
      ),
      'Demande signature enregistrée',
    );
  }

  Widget _pageAnnexes18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.annexes] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Annexes',
      sousTitre: 'Consolider, alerter, comparer, code ministère',
      cartes: [
        ('${lignes.length}', 'Annexes', ''),
        ('${compte('active')}', 'Actives', 'active'),
        ('${compte('membres')}', 'Avec membres', 'membres'),
        ('${compte('code')}', 'Codes ministère', 'code'),
      ],
      colonnes: const ['Annexe', 'Ville et code', 'Membres', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouvelle annexe',
      onNouveau: etat.isAdmin ? _formulaireAnnexeBureau : null,
      filtresEtat: const [('', 'Toutes'), ('active', 'Actives')],
      railActions:
          (ligne) => [
            (
              'Consolider',
              Icons.account_tree_rounded,
              () => _ouvrir(BureauModule.rapports),
            ),
            (
              'Alerter',
              Icons.notifications_active_rounded,
              ligne == null ? null : () => _alerteAnnexe18(etat, ligne),
            ),
            (
              'Comparer',
              Icons.compare_arrows_rounded,
              () => _ouvrir(BureauModule.rapports),
            ),
            (
              'Code ministère',
              Icons.key_rounded,
              ligne == null ? null : () => _apercu18('Annexes', ligne),
            ),
            (
              'Activité projection',
              Icons.connected_tv_rounded,
              ligne == null || ligne.id.isEmpty
                  ? null
                  : () => _activiteProjectionAnnexe18(etat, ligne),
            ),
          ],
    );
  }

  Future<void> _alerteAnnexe18(AppState etat, BureauLigne ligne) async {
    final message = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Alerter · ${ligne.titre}',
      cleBrouillon: 'alerte_annexe_${ligne.id}',
      champs: [('Message *', message, true)],
      valider: 'Envoyer alerte',
    );
    if (!ok || message.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.createMessageInterne(
        sujet: 'Alerte annexe, ${ligne.titre}',
        corps: message.text.trim(),
      ),
      'Alerte annexe enregistrée',
    );
  }

  Future<void> _activiteProjectionAnnexe18(
    AppState etat,
    BureauLigne ligne,
  ) async {
    try {
      final detail = await etat.api.getAnnexeDetail(ligne.id);
      if (!mounted) return;
      final projection = detail.projection;
      await showDialog<void>(
        context: context,
        builder:
            (dialog) => AlertDialog(
              title: Text('Projection · ${ligne.titre}'),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Supervision mère, lecture seule. '
                        'Autonomie annexe intacte.',
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        dense: true,
                        title: const Text('Demandes, 30 jours'),
                        trailing: Text('${projection.demandes}'),
                      ),
                      ListTile(
                        dense: true,
                        title: const Text('En attente'),
                        trailing: Text('${projection.enAttente}'),
                      ),
                      ListTile(
                        dense: true,
                        title: const Text('Projetées'),
                        trailing: Text('${projection.projetees}'),
                      ),
                      ListTile(
                        dense: true,
                        title: const Text('Directes'),
                        trailing: Text('${projection.directes}'),
                      ),
                      ListTile(
                        dense: true,
                        title: const Text('Locales'),
                        trailing: Text('${projection.locales}'),
                      ),
                      ListTile(
                        dense: true,
                        title: const Text('Sessions tablette actives'),
                        trailing: Text('${projection.sessionsActives}'),
                      ),
                      if (projection.recentes.isNotEmpty) ...[
                        const Divider(),
                        const Text(
                          'Récentes',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        for (final recente in projection.recentes.take(10))
                          ListTile(
                            dense: true,
                            title: Text(recente.titre),
                            subtitle: Text(
                              [
                                recente.type,
                                recente.statut,
                                recente.transport,
                                if (recente.direct) 'direct',
                                if (recente.envoyeurNom.isNotEmpty)
                                  recente.envoyeurNom,
                              ].join(' · '),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Fermer'),
                ),
              ],
            ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Activité projection indisponible. $e')),
      );
    }
  }

  Widget _pageBudgets18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.budgets] ?? const [];
    final depasses = lignes.where((l) => l.valeur.contains('dépassé')).length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Budgets départements',
      sousTitre: 'Enveloppes, validations, écarts, mois en cours',
      cartes: [
        ('${lignes.length}', 'Enveloppes', ''),
        ('$depasses', 'Dépassements', 'dépassé'),
        (formatFcfa(_donnees.recettesMois), 'Recettes du mois', ''),
        (formatFcfa(_donnees.depensesMois), 'Dépenses du mois', ''),
      ],
      colonnes: const ['Département', 'Prévu et réel', 'Écart', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouvelle enveloppe',
      onNouveau: () => _formulaireBudget18(etat),
      actionsBarre: [
        OutlinedButton.icon(
          onPressed: () => _periodeBudget18(etat),
          icon: const Icon(Icons.calendar_month_rounded, size: 16),
          label: const Text('Période'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
      ],
      filtresEtat: const [('', 'Tous'), ('dépassé', 'Dépassés')],
      railActions:
          (ligne) => [
            (
              'Modifier enveloppe',
              Icons.edit_rounded,
              ligne == null ? null : () => _formulaireBudget18(etat, ligne),
            ),
            (
              'Valider dépenses',
              Icons.verified_rounded,
              () => _ouvrir(BureauModule.comptabilite),
            ),
            (
              'Rapport écarts',
              Icons.assessment_rounded,
              () => _ouvrir(BureauModule.rapports),
            ),
          ],
    );
  }

  Future<void> _formulaireBudget18(AppState etat, [BureauLigne? ligne]) async {
    final groupes =
        _donnees.groupes
            .where((g) => g.type == BureauGroupeType.departement)
            .toList();
    if (groupes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun département chargé.')),
      );
      return;
    }
    var departementId = ligne?.id ?? groupes.first.id;
    final montant = TextEditingController();
    final mois = TextEditingController(text: '${DateTime.now().month}');
    final annee = TextEditingController(text: '${DateTime.now().year}');
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => StatefulBuilder(
            builder:
                (dialog, maj) => AlertDialog(
                  title: Text(
                    ligne == null ? 'Nouvelle enveloppe' : 'Modifier enveloppe',
                  ),
                  content: SizedBox(
                    width: 440,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue:
                              groupes.any((g) => g.id == departementId)
                                  ? departementId
                                  : groupes.first.id,
                          decoration: const InputDecoration(
                            labelText: 'Département',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            for (final g in groupes)
                              DropdownMenuItem(value: g.id, child: Text(g.nom)),
                          ],
                          onChanged:
                              (v) =>
                                  maj(() => departementId = v ?? departementId),
                        ),
                        const SizedBox(height: 12),
                        _champ(montant, 'Montant prévu FCFA', requis: true),
                        _champ(mois, 'Mois 1 à 12', requis: true),
                        _champ(annee, 'Année', requis: true),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Retour'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true) return;
    final valeur = int.tryParse(montant.text.replaceAll(' ', '')) ?? 0;
    if (valeur <= 0) return;
    await _action18(
      () => etat.api.creerBudgetDepartement(
        departementId: departementId,
        annee: int.tryParse(annee.text) ?? DateTime.now().year,
        mois: (int.tryParse(mois.text) ?? DateTime.now().month).clamp(1, 12),
        montantPrevu: valeur,
      ),
      'Enveloppe enregistrée, ${formatFcfa(valeur)}',
    );
  }

  Future<void> _periodeBudget18(AppState etat) async {
    final mois = TextEditingController(text: '${DateTime.now().month}');
    final annee = TextEditingController(text: '${DateTime.now().year}');
    final ok = await _dialogueFormulaire('Période budgets', [
      _champ(mois, 'Mois 1 à 12', requis: true),
      _champ(annee, 'Année', requis: true),
    ], valider: 'Comparer');
    if (!ok || !mounted) return;
    try {
      final suivi = await etat.api.getSuiviDepartements(
        annee: int.tryParse(annee.text) ?? DateTime.now().year,
        mois: (int.tryParse(mois.text) ?? 1).clamp(1, 12),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder:
            (dialog) => AlertDialog(
              title: Text('Budgets ${suivi.mois}/${suivi.annee}'),
              content: SizedBox(
                width: 560,
                height: 380,
                child: ListView(
                  children: [
                    ListTile(
                      dense: true,
                      title: const Text('Total prévu'),
                      trailing: Text(formatFcfa(suivi.totalPrevuFcfa)),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text('Total réel'),
                      trailing: Text(formatFcfa(suivi.totalReelFcfa)),
                    ),
                    const Divider(),
                    for (final l in suivi.parDepartements)
                      ListTile(
                        dense: true,
                        title: Text(l.departement),
                        subtitle: Text(
                          'Prévu ${formatFcfa(l.prevuFcfa)} · réel ${formatFcfa(l.reelFcfa)}',
                        ),
                        trailing: Text(formatFcfa(l.ecartFcfa)),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Retour'),
                ),
              ],
            ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : 'Période refusée.'),
        ),
      );
    }
  }

  Widget _pageEnfants18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.enfants] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Enfants',
      sousTitre:
          'Enregistrement, remise parent, classes, sécurité, données minimales',
      cartes: [
        ('${compte('Présent')}', 'Présents', 'Présent'),
        ('${compte('Enregistrement')}', 'Enregistrés', 'Enregistrement'),
        ('${compte('Classe')}', 'Classes', 'Classe'),
        ('${compte('Alerte')}', 'Alertes sécurité', 'Alerte'),
      ],
      colonnes: const ['Enfant', 'Classe et parent', 'État', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouvel enfant',
      onNouveau: () => _formulaireEnfant18(etat),
      actionsBarre: [
        OutlinedButton.icon(
          onPressed: () => _formulaireClasse18(etat),
          icon: const Icon(Icons.meeting_room_rounded, size: 16),
          label: const Text('Nouvelle classe'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
      ],
      filtresEtat: const [
        ('', 'Tous'),
        ('Présent', 'Présents'),
        ('Enregistrement', 'Enregistrés'),
        ('Classe', 'Classes'),
        ('Alerte', 'Alertes'),
      ],
      railActions:
          (ligne) => [
            (
              'Marquer présent',
              Icons.how_to_reg_rounded,
              ligne == null ||
                      ligne.detail.startsWith('Enregistrement') ||
                      ligne.detail.startsWith('Classe ·')
                  ? null
                  : () => _action18(
                    () => etat.api.setEnfantEcodimPresent(
                      ligne.id,
                      present: true,
                    ),
                    'Enfant présent',
                  ),
            ),
            (
              'Remise parent',
              Icons.family_restroom_rounded,
              ligne == null ||
                      ligne.detail.startsWith('Enregistrement') ||
                      ligne.detail.startsWith('Classe ·')
                  ? null
                  : () => _action18(
                    () => etat.api.setEnfantEcodimPresent(
                      ligne.id,
                      present: false,
                    ),
                    'Remise parent enregistrée',
                  ),
            ),
            (
              'Alerte sécurité',
              Icons.warning_amber_rounded,
              ligne == null || !ligne.detail.startsWith('Enregistrement')
                  ? null
                  : () => _alerteEnfant18(etat, ligne),
            ),
            (
              'Supprimer',
              Icons.delete_outline_rounded,
              ligne == null ||
                      ligne.detail.startsWith('Enregistrement') ||
                      ligne.detail.startsWith('Classe ·')
                  ? null
                  : () async {
                    if (await _confirmer18(
                      'Supprimer enfant',
                      'Supprimer ${ligne.titre} de la liste enfants ?',
                    )) {
                      await _action18(
                        () => etat.api.deleteEnfantEcodim(ligne.id),
                        'Enfant supprimé',
                      );
                    }
                  },
            ),
          ],
    );
  }

  Future<void> _formulaireEnfant18(AppState etat) async {
    final nom = TextEditingController();
    final classe = TextEditingController();
    final parent = TextEditingController();
    final telephone = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Nouvel enfant',
      cleBrouillon: 'enfant_nouveau',
      champs: [
        ('Nom enfant *', nom, false),
        ('Classe', classe, false),
        ('Parent', parent, false),
        ('Téléphone parent', telephone, false),
      ],
    );
    if (!ok || nom.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.createEnfantEcodim(
        nom: nom.text.trim(),
        classe: classe.text.trim().isEmpty ? null : classe.text.trim(),
        parentNom: parent.text.trim().isEmpty ? null : parent.text.trim(),
        telephone: telephone.text.trim().isEmpty ? null : telephone.text.trim(),
      ),
      'Enfant enregistré',
    );
  }

  Future<void> _formulaireClasse18(AppState etat) async {
    final nom = TextEditingController();
    final salle = TextEditingController();
    final ageMin = TextEditingController();
    final ageMax = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Nouvelle classe',
      cleBrouillon: 'classe_nouvelle',
      champs: [
        ('Nom classe *', nom, false),
        ('Salle', salle, false),
        ('Âge minimum', ageMin, false),
        ('Âge maximum', ageMax, false),
      ],
    );
    if (!ok || nom.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.createClasseEnfant(
        nom: nom.text.trim(),
        salle: salle.text.trim().isEmpty ? null : salle.text.trim(),
        ageMin: int.tryParse(ageMin.text),
        ageMax: int.tryParse(ageMax.text),
      ),
      'Classe créée',
    );
  }

  Future<void> _alerteEnfant18(AppState etat, BureauLigne ligne) async {
    final message = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Alerte sécurité · ${ligne.titre}',
      cleBrouillon: 'alerte_enfant_${ligne.id}',
      champs: [('Message alerte *', message, true)],
      valider: 'Envoyer alerte',
    );
    if (!ok || message.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.alerteCheckinEnfant(
        checkinId: ligne.id,
        message: message.text.trim(),
      ),
      'Alerte sécurité envoyée',
    );
  }

  Widget _pageFormation18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.formation] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Formation',
      sousTitre: 'Parcours, présence, certificats, école biblique',
      cartes: [
        ('${compte('Parcours')}', 'Parcours', 'Parcours'),
        ('${compte('Présence formation')}', 'Présences', 'Présence formation'),
        ('${compte('Certificat')}', 'Certificats', 'Certificat'),
        ('${compte('termine')}', 'Terminés', 'termine'),
      ],
      colonnes: const ['Titre', 'Parcours et présence', 'État', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouveau parcours',
      onNouveau: () => _formulaireCours18(etat),
      actionsBarre: [
        OutlinedButton.icon(
          onPressed: () => _inscrireFormation18(etat),
          icon: const Icon(Icons.how_to_reg_rounded, size: 16),
          label: const Text('Inscrire présence'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
        OutlinedButton.icon(
          onPressed: () => _certificatFormation18(etat),
          icon: const Icon(Icons.workspace_premium_rounded, size: 16),
          label: const Text('Certificat'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
      ],
      filtresEtat: const [
        ('', 'Tous'),
        ('Parcours', 'Parcours'),
        ('Présence formation', 'Présence'),
        ('Certificat', 'Certificats'),
      ],
      railActions:
          (ligne) => [
            (
              'Modifier parcours',
              Icons.edit_rounded,
              ligne == null || !ligne.detail.startsWith('Parcours')
                  ? null
                  : () => _formulaireCours18(etat, ligne),
            ),
            (
              'Archiver certificat',
              Icons.archive_rounded,
              ligne == null || !ligne.detail.startsWith('Certificat')
                  ? null
                  : () => _action18(
                    () => etat.api.modifierCertificatFormation(ligne.id, {
                      'statut': 'archive',
                    }),
                    'Certificat archivé',
                  ),
            ),
            (
              'Supprimer',
              Icons.delete_outline_rounded,
              ligne == null || ligne.detail.startsWith('Présence formation')
                  ? null
                  : () async {
                    if (await _confirmer18(
                      'Supprimer formation',
                      'Supprimer ${ligne.titre} ?',
                    )) {
                      await _action18(
                        () =>
                            ligne.detail.startsWith('Certificat')
                                ? etat.api.supprimerCertificatFormation(
                                  ligne.id,
                                )
                                : etat.api.deleteCoursEcole(ligne.id),
                        'Formation supprimée',
                      );
                    }
                  },
            ),
          ],
    );
  }

  Future<void> _formulaireCours18(AppState etat, [BureauLigne? ligne]) async {
    final titre = TextEditingController(text: ligne?.titre ?? '');
    final description = TextEditingController();
    final niveau = TextEditingController(text: 'debutant');
    final ok = await _tiroir18(
      titre: ligne == null ? 'Nouveau parcours' : 'Modifier parcours',
      cleBrouillon: 'cours_${ligne?.id ?? 'nouveau'}',
      champs: [
        ('Titre *', titre, false),
        ('Description', description, true),
        ('Niveau, debutant intermediaire avance', niveau, false),
      ],
      valider: ligne == null ? 'Créer' : 'Enregistrer',
    );
    if (!ok || titre.text.trim().isEmpty) return;
    await _action18(
      () =>
          ligne == null
              ? etat.api.createCoursEcole(
                titre: titre.text.trim(),
                description: description.text.trim(),
                niveau: niveau.text.trim(),
              )
              : etat.api.updateCoursEcole(
                ligne.id,
                titre: titre.text.trim(),
                description: description.text.trim(),
                niveau: niveau.text.trim(),
              ),
      'Parcours enregistré',
    );
  }

  Future<void> _inscrireFormation18(AppState etat) async {
    final cours =
        (_donnees.lignes[BureauModule.formation] ?? const [])
            .where((l) => l.detail.startsWith('Parcours'))
            .toList();
    if (cours.isEmpty) return;
    final membre = await _choisirMembre18('Inscrire, choisir membre');
    if (membre == null || !mounted) return;
    final choix = await showDialog<BureauLigne>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: const Text('Choisir parcours'),
            content: SizedBox(
              width: 420,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in cours)
                    ListTile(
                      dense: true,
                      title: Text(c.titre),
                      subtitle: Text(c.detail),
                      onTap: () => Navigator.pop(dialog, c),
                    ),
                ],
              ),
            ),
          ),
    );
    if (choix == null) return;
    await _action18(
      () => etat.api.inscrireEcole(coursId: choix.id, memberId: membre.id),
      'Présence formation inscrite',
    );
  }

  Future<void> _certificatFormation18(AppState etat) async {
    final membre = await _choisirMembre18('Certificat, choisir membre');
    if (membre == null || !mounted) return;
    final titre = TextEditingController(text: 'Certificat de formation');
    final reference = TextEditingController();
    final ok = await _tiroir18(
      titre: 'Certificat · ${membre.nom}',
      cleBrouillon: 'certificat_${membre.id}',
      champs: [('Titre *', titre, false), ('Référence', reference, false)],
      valider: 'Émettre',
    );
    if (!ok || titre.text.trim().isEmpty) return;
    await _action18(
      () => etat.api.creerCertificatFormation({
        'member_id': membre.id,
        'titre': titre.text.trim(),
        if (reference.text.trim().isNotEmpty)
          'reference': reference.text.trim(),
      }),
      'Certificat émis',
    );
  }

  /// Prédication et Louange, routes migration 096.
  /// Versets Bible, notes, tonalités, programme,
  /// répétition, Envoyer projection vers régie réelle.
  Widget _pageRegie18(
    AppState etat,
    double marge, {
    required bool predication,
  }) {
    final module =
        predication ? BureauModule.predication : BureauModule.louange;
    final lignes = _donnees.lignes[module] ?? const [];
    int compte(String mot) => lignes.where((l) => l.valeur == mot).length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: predication ? 'Prédication' : 'Louange',
      sousTitre:
          predication
              ? 'Versets Bible, notes, préparation, projection'
              : 'Tonalités, programme, répétition, projection',
      cartes: [
        ('${lignes.length}', predication ? 'Préparations' : 'Programmes', ''),
        ('${compte('brouillon')}', 'Brouillons', 'brouillon'),
        ('${compte('pret')}', 'Prêts', 'pret'),
        (
          '${compte(predication ? 'projete' : 'repetition')}',
          predication ? 'Projetés' : 'Répétitions',
          predication ? 'projete' : 'repetition',
        ),
      ],
      colonnes:
          predication
              ? const ['Titre', 'Référence biblique', 'État', 'Action']
              : const ['Programme', 'Chants et tonalités', 'État', 'Action'],
      lignes: lignes,
      nouveauLibelle:
          predication ? 'Nouvelle préparation' : 'Nouveau programme',
      onNouveau: () => _formulaireRegie18(etat, predication: predication),
      filtresEtat: [
        ('', 'Tous'),
        ('brouillon', 'Brouillons'),
        ('pret', 'Prêts'),
        if (!predication) ('repetition', 'Répétitions'),
        ('projete', 'Projetés'),
        ('archive', 'Archivés'),
      ],
      railActions:
          (ligne) => [
            (
              'Modifier',
              Icons.edit_rounded,
              ligne == null
                  ? null
                  : () => _formulaireRegie18(
                    etat,
                    predication: predication,
                    ligne: ligne,
                  ),
            ),
            (
              'Envoyer projection',
              Icons.monitor_rounded,
              ligne == null
                  ? null
                  : () async {
                    await _action18(
                      () =>
                          predication
                              ? etat.api.modifierPreparationPredication(
                                ligne.id,
                                {'statut': 'projete'},
                              )
                              : etat.api.modifierProgrammeLouange(ligne.id, {
                                'statut': 'projete',
                              }),
                      'Envoyé projection',
                    );
                    if (mounted) _ouvrir(BureauModule.projection);
                  },
            ),
            (
              'Archiver',
              Icons.archive_rounded,
              ligne == null
                  ? null
                  : () => _action18(
                    () =>
                        predication
                            ? etat.api.modifierPreparationPredication(
                              ligne.id,
                              {'statut': 'archive'},
                            )
                            : etat.api.modifierProgrammeLouange(ligne.id, {
                              'statut': 'archive',
                            }),
                    'Archivé',
                  ),
            ),
            (
              'Supprimer',
              Icons.delete_outline_rounded,
              ligne == null
                  ? null
                  : () async {
                    if (await _confirmer18(
                      'Supprimer',
                      'Supprimer ${ligne.titre} ?',
                    )) {
                      await _action18(
                        () =>
                            predication
                                ? etat.api.supprimerPreparationPredication(
                                  ligne.id,
                                )
                                : etat.api.supprimerProgrammeLouange(ligne.id),
                        'Supprimé',
                      );
                    }
                  },
            ),
          ],
    );
  }

  Future<void> _formulaireRegie18(
    AppState etat, {
    required bool predication,
    BureauLigne? ligne,
  }) async {
    final titre = TextEditingController(text: ligne?.titre ?? '');
    final detail = TextEditingController(text: ligne?.detail ?? '');
    final contenu = TextEditingController();
    final date = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final statut = TextEditingController(text: ligne?.valeur ?? 'brouillon');
    final ok = await _tiroir18(
      titre:
          ligne == null
              ? (predication ? 'Nouvelle préparation' : 'Nouveau programme')
              : 'Modifier · ${ligne.titre}',
      cleBrouillon:
          '${predication ? 'predication' : 'louange'}_${ligne?.id ?? 'nouveau'}',
      champReferenceBible: predication ? detail : null,
      champs: [
        ('Titre *', titre, false),
        (
          predication
              ? 'Référence biblique'
              : 'Chants et tonalités, un par ligne',
          detail,
          !predication,
        ),
        (
          predication ? 'Versets Bible et notes' : 'Répétition, notes',
          contenu,
          true,
        ),
        ('Date AAAA-MM-JJ', date, false),
        (
          predication
              ? 'État, brouillon pret projete archive'
              : 'État, brouillon repetition pret projete archive',
          statut,
          false,
        ),
      ],
      valider: ligne == null ? 'Créer' : 'Enregistrer',
    );
    if (!ok || titre.text.trim().isEmpty) return;
    final champs =
        predication
            ? <String, dynamic>{
              'titre': titre.text.trim(),
              'reference_biblique': detail.text.trim(),
              'notes': contenu.text.trim(),
              'date_culte': date.text.trim(),
              'statut': statut.text.trim(),
            }
            : <String, dynamic>{
              'titre': titre.text.trim(),
              'chants': detail.text.trim(),
              'date_service': date.text.trim(),
              'statut': statut.text.trim(),
            };
    await _action18(
      () =>
          ligne == null
              ? (predication
                  ? etat.api.creerPreparationPredication(champs)
                  : etat.api.creerProgrammeLouange(champs))
              : (predication
                  ? etat.api.modifierPreparationPredication(ligne.id, champs)
                  : etat.api.modifierProgrammeLouange(ligne.id, champs)),
      predication ? 'Préparation enregistrée' : 'Programme enregistré',
    );
  }

  Widget _pageCommunication18(AppState etat, double marge) {
    final lignes = _donnees.lignes[BureauModule.communication] ?? const [];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Communication',
      sousTitre: 'Cible, consentement, canal, programmer, statistiques',
      cartes: [
        ('${compte('Annonce')}', 'Annonces', 'Annonce'),
        ('${compte('Campagne')}', 'Campagnes', 'Campagne'),
        ('${compte('programme')}', 'Programmées', 'programme'),
        ('${compte('envoyee')}', 'Envoyées', 'envoyee'),
      ],
      colonnes: const ['Titre', 'Cible et canal', 'État', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouvelle campagne',
      onNouveau: () => _formulaireCampagne18(etat),
      actionsBarre: [
        OutlinedButton.icon(
          onPressed: () => _formulaireModuleAction(BureauModule.communication),
          icon: const Icon(Icons.campaign_rounded, size: 16),
          label: const Text('Nouvelle annonce'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
      ],
      filtresEtat: const [
        ('', 'Tous'),
        ('Annonce', 'Annonces'),
        ('Campagne', 'Campagnes'),
        ('programme', 'Programmées'),
      ],
      railActions:
          (ligne) => [
            (
              'Programmer',
              Icons.schedule_rounded,
              ligne == null || !ligne.detail.startsWith('Campagne')
                  ? null
                  : () => _action18(
                    () => etat.api.modifierCampagneCommunication(ligne.id, {
                      'statut': 'programme',
                      'programmee_le':
                          DateTime.now()
                              .add(const Duration(hours: 1))
                              .toUtc()
                              .toIso8601String(),
                    }),
                    'Campagne programmée',
                  ),
            ),
            (
              'Statistiques',
              Icons.bar_chart_rounded,
              ligne == null ? null : () => _apercu18('Communication', ligne),
            ),
            (
              'Supprimer',
              Icons.delete_outline_rounded,
              ligne == null
                  ? null
                  : () async {
                    if (await _confirmer18(
                      'Supprimer communication',
                      'Supprimer ${ligne.titre} ?',
                    )) {
                      await _action18(
                        () =>
                            ligne.detail.startsWith('Campagne')
                                ? etat.api.supprimerCampagneCommunication(
                                  ligne.id,
                                )
                                : etat.api.deleteAnnonce(ligne.id),
                        'Communication supprimée',
                      );
                    }
                  },
            ),
          ],
    );
  }

  Future<void> _formulaireCampagne18(AppState etat) async {
    final titre = TextEditingController();
    final message = TextEditingController();
    final cible = TextEditingController(text: 'tous');
    final canal = TextEditingController(text: 'application');
    final ok = await _tiroir18(
      titre: 'Nouvelle campagne ciblée',
      cleBrouillon: 'campagne_nouvelle',
      champs: [
        ('Titre *', titre, false),
        ('Message *', message, true),
        (
          'Cible, tous membres visiteurs cellule departement annexes',
          cible,
          false,
        ),
        ('Canal, application courriel sms whatsapp', canal, false),
      ],
    );
    if (!ok || titre.text.trim().isEmpty || message.text.trim().isEmpty) {
      return;
    }
    await _action18(
      () => etat.api.creerCampagneCommunication({
        'titre': titre.text.trim(),
        'message': message.text.trim(),
        'cible': cible.text.trim(),
        'canal': canal.text.trim(),
        'consentement_requis': true,
        'statut': 'brouillon',
      }),
      'Campagne créée, consentement requis',
    );
  }

  /// Événements et équipes, rotations remplacements répétitions.
  Widget _pageEquipes18(AppState etat, double marge) {
    final lignesBrutes =
        _donnees.lignes[BureauModule.departements] ?? const <BureauLigne>[];
    final idsGroupes = {for (final g in _donnees.groupes) g.id};
    final lignes = <BureauLigne>[
      for (final g in _donnees.groupes)
        BureauLigne(
          g.nom,
          switch (g.type) {
            BureauGroupeType.departement => 'Département · ${g.detail}',
            BureauGroupeType.famille => 'Famille · ${g.detail}',
            BureauGroupeType.cellule => 'Cellule · ${g.detail}',
          },
          '${g.membres} membres',
          g.id,
        ),
      ...lignesBrutes.where((l) => !idsGroupes.contains(l.id)),
      ...(_donnees.lignes[BureauModule.evenements] ?? const <BureauLigne>[]),
    ];
    int compte(String mot) =>
        lignes
            .where(
              (l) => normaliserRecherche(
                '${l.detail} ${l.valeur}',
              ).contains(normaliserRecherche(mot)),
            )
            .length;
    return _motif18(
      etat: etat,
      marge: marge,
      titre: 'Événements et équipes',
      sousTitre: 'Équipes, rotations, remplacements, répétitions, événements',
      cartes: [
        ('${_donnees.groupes.length}', 'Équipes', 'Département'),
        ('${compte('Rotation')}', 'Rotations', 'Rotation'),
        ('${compte('Équipe')}', 'Serviteurs', 'Équipe'),
        (
          '${(_donnees.lignes[BureauModule.evenements] ?? const []).length}',
          'Événements',
          '',
        ),
      ],
      colonnes: const ['Nom', 'Type et détail', 'État', 'Action'],
      lignes: lignes,
      nouveauLibelle: 'Nouvelle équipe',
      onNouveau: () => _formulaireGroupe(etat, BureauGroupeType.departement),
      actionsBarre: [
        OutlinedButton.icon(
          onPressed: () => _groupesComplet18(etat, marge),
          icon: const Icon(Icons.groups_rounded, size: 16),
          label: const Text('Départements et cellules'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
        OutlinedButton.icon(
          onPressed: () => _formulaireModuleAction(BureauModule.evenements),
          icon: const Icon(Icons.calendar_month_rounded, size: 16),
          label: const Text('Nouvel événement'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
        OutlinedButton.icon(
          onPressed: () => _nouvelleRotation18(etat),
          icon: const Icon(Icons.swap_horiz_rounded, size: 16),
          label: const Text('Rotation'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
      ],
      filtresEtat: const [
        ('', 'Tous'),
        ('Département', 'Équipes'),
        ('Rotation', 'Rotations'),
        ('Équipe', 'Serviteurs'),
      ],
      railActions:
          (ligne) => [
            (
              'Détail équipe',
              Icons.groups_rounded,
              ligne == null
                  ? null
                  : () {
                    for (final g in _donnees.groupes) {
                      if (g.id == ligne.id) {
                        _detailGroupe(etat, g);
                        return;
                      }
                    }
                    _apercu18('Événements et équipes', ligne);
                  },
            ),
            (
              'Remplacement rotation',
              Icons.swap_horiz_rounded,
              () => _nouvelleRotation18(etat),
            ),
            (
              'Répétition louange',
              Icons.music_note_rounded,
              () => _ouvrir(BureauModule.louange),
            ),
          ],
    );
  }

  void _groupesComplet18(AppState etat, double marge) {
    _maj(() => _groupesComplet = true);
  }

  Future<void> _nouvelleRotation18(AppState etat) async {
    final membre = await _choisirMembre18('Rotation, choisir serviteur');
    if (membre == null || !mounted) return;
    final groupes =
        _donnees.groupes
            .where((g) => g.type == BureauGroupeType.departement)
            .toList();
    if (groupes.isEmpty) return;
    final date = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final role = TextEditingController(text: 'Service');
    final ok = await _tiroir18(
      titre: 'Rotation · ${membre.nom}',
      cleBrouillon: 'rotation_${membre.id}',
      champs: [
        ('Date service AAAA-MM-JJ', date, false),
        ('Rôle service', role, false),
      ],
      valider: 'Planifier',
    );
    if (!ok) return;
    await _action18(() async {
      final serviteur = await etat.api.createServiteur(
        memberId: membre.id,
        departementId: groupes.first.id,
        role: role.text.trim(),
      );
      await etat.api.createPlanningServiteur(
        serviteurId: serviteur.id,
        dateService: date.text.trim(),
        roleService: role.text.trim(),
      );
    }, 'Rotation planifiée');
  }
}
