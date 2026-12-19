part of 'bureau_app.dart';

/// Lot 2, membres, groupes, cultes, présences, visiteurs.
/// Même interface mère et tutelle, accès seuls différents.
/// Tableaux denses bureau, rail détail, aucun écran téléphone.
extension _Lot2Ecrans on _BureauCoquilleState {
  BureauSourceLot2? get _source2 =>
      widget.source is BureauSourceLot2
          ? widget.source as BureauSourceLot2
          : null;

  bool get _moduleLot2 => const {
    BureauModule.membres,
    BureauModule.cultes,
    BureauModule.visiteurs,
    BureauModule.departements,
  }.contains(_module);

  String _nomMembre(String id) {
    for (final m in _donnees.membresLot2) {
      if (m.id == id) return m.nom;
    }
    return '';
  }

  String _dateHeure(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    String deux(int v) => v.toString().padLeft(2, '0');
    const mois = [
      'janv.',
      'févr.',
      'mars',
      'avr.',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.',
    ];
    return '${d.day} ${mois[d.month - 1]} ${deux(d.hour)}:${deux(d.minute)}';
  }

  String _heure(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${deux(d.hour)}:${deux(d.minute)}';
  }

  Future<void> _apresEcriture(BureauEcriture r, String message) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(r.enFile ? '$message · en file hors ligne' : message),
      ),
    );
    await _charger();
  }

  Future<void> _erreur(Object e) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(e is ApiException ? e.message : 'Action refusée.'),
      ),
    );
  }

  Widget _pageLot2(AppState etat, double marge) {
    return switch (_module) {
      BureauModule.membres => _pageMembres(etat, marge),
      BureauModule.cultes => _pageCultes(etat, marge),
      BureauModule.visiteurs => _pageVisiteurs(etat, marge),
      _ => _pageGroupes(etat, marge),
    };
  }

  Widget _barreOutils({
    required String hint,
    required int lignes,
    List<Widget> extras = const [],
    required VoidCallback onNouveau,
    required String nouveauLibelle,
    VoidCallback? onImprimer,
  }) {
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: SizedBox(
                height: 32,
                child: TextField(
                  onChanged: (v) => _maj(() => _filtreModule = v),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: hint,
                    prefixIcon: const Icon(Icons.search_rounded, size: 17),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ...extras,
          const Expanded(child: SizedBox()),
          if (onImprimer != null) ...[
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: onImprimer,
              icon: const Icon(Icons.print_rounded, size: 16),
              label: const Text('PDF'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: onNouveau,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: Text(nouveauLibelle),
            style: FilledButton.styleFrom(
              backgroundColor: BureauCouleurs.bleu,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Widget _tableauDense({
    required List<(String, int)> colonnes,
    required List<List<String>> lignes,
    void Function(int)? onLigne,
    List<Widget Function(int)>? actions,
    double largeurActions = 120,
    Set<int> colonnesDroite = const {},
  }) {
    if (lignes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Text(
          'Aucune donnée.',
          style: TextStyle(color: BureauCouleurs.attenue, fontSize: 13),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 28,
          color: BureauCouleurs.fondDoux,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              for (var i = 0; i < colonnes.length; i++)
                Expanded(
                  flex: colonnes[i].$2,
                  child: _titreColonne(
                    colonnes[i].$1,
                    droite: colonnesDroite.contains(i),
                  ),
                ),
              if (actions != null) SizedBox(width: largeurActions),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 8),
            itemCount: lignes.length,
            itemBuilder: (_, i) {
              final rangee = Container(
                height: 34,
                color: i.isOdd ? BureauCouleurs.fondDoux : Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    for (var c = 0; c < colonnes.length; c++)
                      Expanded(
                        flex: colonnes[c].$2,
                        child: Text(
                          c < lignes[i].length ? lignes[i][c] : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              colonnesDroite.contains(c)
                                  ? TextAlign.right
                                  : TextAlign.left,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                c == 0 ? FontWeight.w700 : FontWeight.w500,
                            color:
                                c == 0
                                    ? BureauCouleurs.texte
                                    : BureauCouleurs.attenue,
                          ),
                        ),
                      ),
                    if (actions != null)
                      SizedBox(width: largeurActions, child: actions[i](i)),
                  ],
                ),
              );
              if (onLigne == null) return rangee;
              return Material(
                color: Colors.transparent,
                child: InkWell(onTap: () => onLigne(i), child: rangee),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _coquillePage(
    AppState etat,
    double marge,
    String titre,
    int compteur,
    Widget barre,
    Widget tableau, {
    Widget? rail,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entetePage(
            etat,
            titre,
            periode: _donnees.horsLigne ? 'Hors ligne · cache' : 'En ligne',
            actions: [
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  _nombre(compteur),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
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
                        barre,
                        const Divider(height: 1, color: BureauCouleurs.bordure),
                        Expanded(child: tableau),
                      ],
                    ),
                  ),
                ),
                if (rail != null) ...[
                  const SizedBox(width: 16),
                  SizedBox(width: 300, child: rail),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<BureauMembre> get _membresFiltres {
    final f = normaliserRecherche(_filtreModule);
    return _donnees.membresLot2.where((m) {
      if (_statutFiltre.isNotEmpty && m.statut != _statutFiltre) return false;
      if (f.isEmpty) return true;
      return normaliserRecherche(
        '${m.nom} ${m.matricule} ${m.departement} ${m.fonction} ${m.cellule} ${m.telephone}',
      ).contains(f);
    }).toList();
  }

  Widget _pageMembres(AppState etat, double marge) {
    final membres = _membresFiltres;
    final actifs =
        _donnees.membresLot2.where((m) => m.statut == 'actif').length;
    final nouveaux =
        _donnees.membresLot2
            .where((m) => m.statut == 'nouveau_converti')
            .length;
    return _coquillePage(
      etat,
      marge,
      'Membres',
      _donnees.membresLot2.length,
      _barreOutils(
        hint: 'Nom, matricule, téléphone…',
        lignes: membres.length,
        extras: [
          for (final s in const [
            ('', 'Tous'),
            ('actif', 'Actifs'),
            ('nouveau_converti', 'Nouveaux'),
            ('inactif', 'Inactifs'),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(s.$2, style: const TextStyle(fontSize: 12)),
                selected: _statutFiltre == s.$1,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => _maj(() => _statutFiltre = s.$1),
              ),
            ),
        ],
        onNouveau: () => _formulaireMembre(etat),
        nouveauLibelle: 'Nouveau',
        onImprimer:
            () => _imprimerListe(
              etat,
              'Liste des membres',
              const ['Membre', 'Matricule', 'Département', 'Statut'],
              membres
                  .map(
                    (m) => [m.nom, m.matricule, m.departement, m.statutLabel],
                  )
                  .toList(),
            ),
      ),
      _tableauDense(
        colonnes: const [
          ('Membre', 5),
          ('Matricule', 3),
          ('Département', 3),
          ('Fonction', 3),
          ('Cellule', 3),
          ('Statut', 2),
          ('Téléphone', 3),
        ],
        lignes:
            membres
                .map(
                  (m) => [
                    m.nom,
                    m.matricule,
                    m.departement,
                    m.fonction,
                    m.cellule,
                    m.statut == 'nouveau_converti' ? 'Nouveau' : m.statutLabel,
                    m.telephone,
                  ],
                )
                .toList(),
        onLigne: (i) => _ficheMembre(etat, membres[i]),
      ),
      rail: _panneau(
        'Effectif',
        enfant: _tableauLignes(
          [
            BureauLigne('Actifs', '', _nombre(actifs)),
            BureauLigne('Nouveaux convertis', '', _nombre(nouveaux)),
            BureauLigne(
              'Départements',
              '',
              _nombre(
                _donnees.groupes
                    .where((g) => g.type == BureauGroupeType.departement)
                    .length,
              ),
            ),
            BureauLigne(
              'Familles',
              '',
              _nombre(
                _donnees.groupes
                    .where((g) => g.type == BureauGroupeType.famille)
                    .length,
              ),
            ),
            BureauLigne(
              'Cellules',
              '',
              _nombre(
                _donnees.groupes
                    .where((g) => g.type == BureauGroupeType.cellule)
                    .length,
              ),
            ),
            BureauLigne('File en attente', '', _nombre(_donnees.fileEnAttente)),
          ],
          colonnes: const ['Indicateur', '', 'Valeur'],
        ),
      ),
    );
  }

  Future<void> _ficheMembre(AppState etat, BureauMembre m) async {
    final statuts =
        await _source2?.historiqueStatuts(etat, m.id) ?? const <BureauLigne>[];
    final historique =
        await _source2?.historique(etat) ?? const <BureauHistorique>[];
    if (!mounted) return;
    final groupes =
        _donnees.affectations
            .where((a) => a.membreId == m.id)
            .map((a) {
              final g =
                  _donnees.groupes.where((g) => g.id == a.groupeId).firstOrNull;
              return g == null ? '' : '${g.type.libelle} · ${g.nom}';
            })
            .where((e) => e.isNotEmpty)
            .toList();
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(m.nom),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        QrImageView(
                          data: payloadQrCarte(m.matricule),
                          size: 132,
                          backgroundColor: Colors.white,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          m.matricule,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final l in [
                            ('Statut', m.statutLabel),
                            ('Département', m.departement),
                            ('Fonction', m.fonction),
                            ('Cellule', m.cellule),
                            ('Téléphone', m.telephone),
                            ('E-mail', m.email),
                          ])
                            if (l.$2.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Text(
                                  '${l.$1} · ${l.$2}',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                          if (groupes.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Groupes',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            for (final g in groupes)
                              Text(g, style: const TextStyle(fontSize: 12.5)),
                          ],
                          if (statuts.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Historique des statuts',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            for (final s in statuts.take(6))
                              Text(
                                '${s.titre} · ${s.detail} · ${s.valeur}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                          ],
                          ..._historiqueLignes(historique, m.nom),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _changerStatut(etat, m);
                },
                child: const Text('Changer le statut'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  _formulaireMembre(etat, m);
                },
                child: const Text('Modifier'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  List<Widget> _historiqueLignes(
    List<BureauHistorique> historique,
    String cible,
  ) {
    final lignes = historique.where((h) => h.cible == cible).take(6).toList();
    if (lignes.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      const Text(
        'Historique bureau',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      for (final h in lignes)
        Text(
          '${h.action} · ${h.avant} → ${h.apres} · ${h.auteur}'
          '${h.motif.isEmpty ? '' : ' · ${h.motif}'} · ${_dateHeure(h.date)}',
          style: const TextStyle(fontSize: 12),
        ),
    ];
  }

  Future<void> _changerStatut(AppState etat, BureauMembre m) async {
    var statut = 'membre';
    final motif = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setLocal) => AlertDialog(
                  title: Text('Statut · ${m.nom}'),
                  content: SizedBox(
                    width: 420,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: statut,
                          decoration: const InputDecoration(
                            labelText: 'Nouveau statut',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'membre',
                              child: Text('Membre'),
                            ),
                            DropdownMenuItem(
                              value: 'sympathisant',
                              child: Text('Sympathisant'),
                            ),
                            DropdownMenuItem(
                              value: 'nouveau_converti',
                              child: Text('Nouveau converti'),
                            ),
                            DropdownMenuItem(
                              value: 'en_formation',
                              child: Text('En formation'),
                            ),
                            DropdownMenuItem(
                              value: 'suspendu',
                              child: Text('Suspendu'),
                            ),
                            DropdownMenuItem(
                              value: 'parti',
                              child: Text('Parti'),
                            ),
                            DropdownMenuItem(
                              value: 'ancien',
                              child: Text('Ancien'),
                            ),
                          ],
                          onChanged:
                              (v) => setLocal(() => statut = v ?? statut),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: motif,
                          decoration: const InputDecoration(
                            labelText: 'Motif',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || _source2 == null) return;
    try {
      final r = await _source2!.changerStatutMembre(
        etat,
        m.id,
        statut,
        motif.text.trim(),
        m.statutLabel,
      );
      await _apresEcriture(r, 'Statut enregistré');
    } catch (e) {
      await _erreur(e);
    }
  }

  Widget _champ(TextEditingController c, String label, {bool requis = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: requis ? '$label *' : label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  Widget _choixListe(
    TextEditingController c,
    String label,
    Iterable<String> valeurs,
  ) {
    final choix = <String>{'', ...valeurs}.toList();
    if (c.text.isNotEmpty && !choix.contains(c.text)) choix.add(c.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StatefulBuilder(
        builder: (context, maj) => DropdownButtonFormField<String>(
          initialValue: c.text,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          items: [
            for (final v in choix)
              DropdownMenuItem(value: v, child: Text(v.isEmpty ? 'Aucun' : v)),
          ],
          onChanged: (v) => maj(() => c.text = v ?? ''),
        ),
      ),
    );
  }

  Future<bool> _dialogueFormulaire(
    String titre,
    List<Widget> champs, {
    String valider = 'Enregistrer',
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(titre),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: champs),
              ),
            ),
            actions: [
              ValueListenableBuilder<String>(
                valueListenable: BureauAutosave.etat,
                builder:
                    (context, etat, _) => Text(
                      etat,
                      style: const TextStyle(
                        fontSize: 12,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(valider),
              ),
            ],
          ),
    );
    return ok == true;
  }

  Future<void> _formulaireMembre(AppState etat, [BureauMembre? m]) async {
    final nom = TextEditingController(text: m?.nom ?? '');
    final tel = TextEditingController(text: m?.telephone ?? '');
    final email = TextEditingController(text: m?.email ?? '');
    final dep = TextEditingController(text: m?.departement ?? '');
    final fonction = TextEditingController(text: m?.fonction ?? '');
    final cellule = TextEditingController(text: m?.cellule ?? '');
    final motif = TextEditingController();
    final autosave = BureauAutosave('membre_${m?.id ?? 'nouveau'}', {
      'nom': nom,
      'tel': tel,
      'email': email,
      'dep': dep,
      'fonction': fonction,
      'cellule': cellule,
      'motif': motif,
    });
    await autosave.demarrer();
    if (!mounted) return;
    final ok = await _dialogueFormulaire(
      m == null ? 'Nouveau membre' : 'Modifier · ${m.nom}',
      [
        if (m != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                QrImageView(
                  data: payloadQrCarte(m.matricule),
                  size: 72,
                  backgroundColor: Colors.white,
                ),
                const SizedBox(width: 14),
                Text(
                  m.matricule,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        _champ(nom, 'Nom complet', requis: true),
        Row(
          children: [
            Expanded(child: _champ(tel, 'Téléphone')),
            const SizedBox(width: 12),
            Expanded(child: _champ(email, 'E-mail')),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _choixListe(dep, 'Département', [
                ...bureauDepartementsPreetablis,
                ..._donnees.groupes
                    .where((g) =>
                        g.type == BureauGroupeType.departement && !g.archive)
                    .map((g) => g.nom),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _choixListe(
                  fonction, 'Fonction', bureauFonctionsPreetablies),
            ),
          ],
        ),
        _choixListe(
          cellule,
          'Cellule',
          _donnees.groupes
              .where((g) => g.type == BureauGroupeType.cellule && !g.archive)
              .map((g) => g.nom),
        ),
        if (m != null) _champ(motif, 'Motif de la correction'),
      ],
    );
    if (ok != true || nom.text.trim().isEmpty || _source2 == null) return;
    try {
      final r = await _source2!.sauverMembre(
        etat,
        id: m?.id,
        nom: nom.text.trim(),
        telephone: tel.text.trim(),
        email: email.text.trim(),
        departement: dep.text.trim(),
        fonction: fonction.text.trim(),
        cellule: cellule.text.trim(),
        statut: m?.statut == 'ancien' ? 'inactif' : (m?.statut ?? 'actif'),
        motif: motif.text.trim(),
        avant: m == null ? '' : '${m.nom} · ${m.departement} · ${m.fonction}',
      );
      await autosave.effacer();
      await _apresEcriture(r, m == null ? 'Membre créé' : 'Membre modifié');
    } catch (e) {
      await _erreur(e);
    }
  }

  Widget _pageGroupes(AppState etat, double marge) {
    final type = BureauGroupeType.values[_ongletLot2.clamp(0, 2)];
    final f = normaliserRecherche(_filtreModule);
    final groupes =
        _donnees.groupes.where((g) {
          if (g.type != type) return false;
          if (f.isEmpty) return true;
          return normaliserRecherche(
            '${g.nom} ${g.detail} ${_nomMembre(g.responsableId)}',
          ).contains(f);
        }).toList();
    return _coquillePage(
      etat,
      marge,
      'Départements et cellules',
      _donnees.groupes.length,
      _barreOutils(
        hint: 'Nom, responsable…',
        lignes: groupes.length,
        extras: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(
                  const ['Départements', 'Familles', 'Cellules'][i],
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _ongletLot2 == i,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => _maj(() => _ongletLot2 = i),
              ),
            ),
        ],
        onNouveau: () => _formulaireGroupe(etat, type),
        nouveauLibelle: 'Nouveau',
        onImprimer:
            () => _imprimerListe(
              etat,
              type.libelle == 'Famille' ? 'Familles' : '${type.libelle}s',
              [type.libelle, type.responsableTitre, 'Membres', 'Détail'],
              groupes
                  .map(
                    (g) => [
                      g.nom,
                      _nomMembre(g.responsableId),
                      '${g.membres}',
                      g.detail,
                    ],
                  )
                  .toList(),
            ),
      ),
      _tableauDense(
        colonnes: [
          (type.libelle, 5),
          (type.responsableTitre, 4),
          ('Membres', 2),
          ('Détail', 5),
        ],
        lignes:
            groupes
                .map(
                  (g) => [
                    g.nom,
                    _nomMembre(g.responsableId),
                    '${g.membres}',
                    g.archive ? 'Archivé' : g.detail,
                  ],
                )
                .toList(),
        onLigne: (i) => _detailGroupe(etat, groupes[i]),
      ),
      rail: _panneau(
        'Responsables',
        enfant: _tableauLignes(
          [
            for (final t in BureauGroupeType.values)
              BureauLigne(
                '${t.libelle}s',
                '',
                '${_donnees.groupes.where((g) => g.type == t && g.responsableId.isNotEmpty).length}'
                    ' / ${_donnees.groupes.where((g) => g.type == t).length}',
              ),
            BureauLigne(
              'Sans responsable',
              '',
              '${_donnees.groupes.where((g) => g.responsableId.isEmpty).length}',
            ),
          ],
          colonnes: const ['Groupe', '', 'Pourvus'],
        ),
      ),
    );
  }

  Future<void> _detailGroupe(AppState etat, BureauGroupe g) async {
    final historique =
        await _source2?.historique(etat) ?? const <BureauHistorique>[];
    if (!mounted) return;
    final affectations =
        _donnees.affectations
            .where((a) => a.type == g.type && a.groupeId == g.id)
            .toList();
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('${g.type.libelle} · ${g.nom}'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${g.type.responsableTitre} · '
                      '${g.responsableId.isEmpty ? 'à nommer' : _nomMembre(g.responsableId)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (g.detail.isNotEmpty)
                      Text(g.detail, style: const TextStyle(fontSize: 12.5)),
                    const SizedBox(height: 12),
                    const Text(
                      'Membres du groupe',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (affectations.isEmpty)
                      const Text(
                        'Aucun membre affecté.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    for (final a in affectations)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _nomMembre(a.membreId),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Retirer',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                              size: 17,
                            ),
                            onPressed: () async {
                              Navigator.pop(context);
                              await _affecter(etat, g, a.membreId, a.id);
                            },
                          ),
                        ],
                      ),
                    ..._historiqueLignes(historique, g.nom),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _choisirMembre(
                    etat,
                    'Ajouter un membre',
                    (m) => _affecter(etat, g, m.id, null),
                  );
                },
                child: const Text('Ajouter un membre'),
              ),
              if (g.responsableId.isNotEmpty)
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _formulaireGroupe(etat, g.type, g: g, revoquer: true);
                  },
                  child: const Text('Révoquer le responsable'),
                ),
              if (g.type == BureauGroupeType.departement)
                TextButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    if (_source2 == null) return;
                    try {
                      final r = await _source2!.sauverGroupe(
                        etat,
                        type: g.type,
                        id: g.id,
                        nom: g.nom,
                        detail: g.detail,
                        responsableId: g.responsableId,
                        archive: !g.archive,
                        motif: g.archive ? 'Réactivation' : 'Archivage',
                        avant: g.nom,
                      );
                      await _apresEcriture(
                        r,
                        g.archive
                            ? 'Département réactivé'
                            : 'Département archivé',
                      );
                    } catch (e) {
                      await _erreur(e);
                    }
                  },
                  child: Text(g.archive ? 'Réactiver' : 'Archiver'),
                ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  _formulaireGroupe(etat, g.type, g: g);
                },
                child: Text(
                  g.responsableId.isEmpty
                      ? 'Nommer le responsable'
                      : 'Modifier',
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  Future<void> _affecter(
    AppState etat,
    BureauGroupe g,
    String membreId,
    String? affectationId,
  ) async {
    if (_source2 == null) return;
    try {
      final r = await _source2!.affecterGroupe(
        etat,
        type: g.type,
        membreId: membreId,
        groupeId: g.id,
        affectationId: affectationId,
      );
      await _apresEcriture(
        r,
        affectationId == null ? 'Membre ajouté' : 'Membre retiré',
      );
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _choisirMembre(
    AppState etat,
    String titre,
    Future<void> Function(BureauMembre) action,
  ) async {
    var filtre = '';
    final choisi = await showDialog<BureauMembre>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder: (context, setLocal) {
              final f = normaliserRecherche(filtre);
              final membres =
                  _donnees.membresLot2
                      .where(
                        (m) =>
                            f.isEmpty ||
                            normaliserRecherche(
                              '${m.nom} ${m.matricule}',
                            ).contains(f),
                      )
                      .take(60)
                      .toList();
              return AlertDialog(
                title: Text(titre),
                content: SizedBox(
                  width: 480,
                  height: 420,
                  child: Column(
                    children: [
                      TextField(
                        autofocus: true,
                        onChanged: (v) => setLocal(() => filtre = v),
                        decoration: const InputDecoration(
                          hintText: 'Nom ou matricule…',
                          prefixIcon: Icon(Icons.search_rounded, size: 17),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.builder(
                          itemCount: membres.length,
                          itemBuilder:
                              (_, i) => ListTile(
                                dense: true,
                                title: Text(
                                  membres[i].nom,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                subtitle: Text(
                                  membres[i].matricule,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onTap: () => Navigator.pop(context, membres[i]),
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler'),
                  ),
                ],
              );
            },
          ),
    );
    if (choisi != null) await action(choisi);
  }

  Future<void> _formulaireGroupe(
    AppState etat,
    BureauGroupeType type, {
    BureauGroupe? g,
    bool revoquer = false,
  }) async {
    final nom = TextEditingController(text: g?.nom ?? '');
    final detail = TextEditingController(text: g?.detail ?? '');
    final motif = TextEditingController();
    var responsableId = revoquer ? '' : (g?.responsableId ?? '');
    final autosave = BureauAutosave('groupe_${g?.id ?? type.name}', {
      'nom': nom,
      'detail': detail,
      'motif': motif,
    });
    await autosave.demarrer();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setLocal) => AlertDialog(
                  title: Text(
                    revoquer
                        ? 'Révoquer · ${g!.nom}'
                        : (g == null
                            ? 'Nouveau · ${type.libelle}'
                            : 'Modifier · ${g.nom}'),
                  ),
                  content: SizedBox(
                    width: 520,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _champ(nom, 'Nom', requis: true),
                          _champ(
                            detail,
                            type == BureauGroupeType.cellule
                                ? 'Quartier, jour, heure'
                                : 'Détail',
                          ),
                          DropdownButtonFormField<String>(
                            initialValue:
                                responsableId.isEmpty ? null : responsableId,
                            decoration: InputDecoration(
                              labelText: type.responsableTitre,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('À nommer'),
                              ),
                              for (final m in _donnees.membresLot2.take(300))
                                DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.nom),
                                ),
                            ],
                            onChanged:
                                (v) => setLocal(() => responsableId = v ?? ''),
                          ),
                          const SizedBox(height: 12),
                          _champ(motif, 'Motif'),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || nom.text.trim().isEmpty || _source2 == null) return;
    try {
      final r = await _source2!.sauverGroupe(
        etat,
        type: type,
        id: g?.id,
        nom: nom.text.trim(),
        detail: detail.text.trim(),
        responsableId: responsableId,
        effacerResponsable: responsableId.isEmpty && g != null,
        motif: motif.text.trim(),
        avant: g == null ? '' : '${g.nom} · ${_nomMembre(g.responsableId)}',
      );
      await autosave.effacer();
      await _apresEcriture(
        r,
        revoquer ? 'Responsable révoqué' : 'Groupe enregistré',
      );
    } catch (e) {
      await _erreur(e);
    }
  }

  Widget _pageCultes(AppState etat, double marge) {
    final f = normaliserRecherche(_filtreModule);
    final cultes =
        _donnees.cultesLot2
            .where(
              (c) =>
                  f.isEmpty ||
                  normaliserRecherche(
                    '${c.titre} ${c.lieu} ${c.dirigeant}',
                  ).contains(f),
            )
            .toList();
    final prochain =
        _donnees.cultesLot2
            .where((c) => (c.dateDebut?.isAfter(DateTime.now()) ?? false))
            .toList()
          ..sort((a, b) => a.debut.compareTo(b.debut));
    return _coquillePage(
      etat,
      marge,
      'Cultes et présences',
      _donnees.cultesLot2.length,
      _barreOutils(
        hint: 'Culte, lieu, dirigeant…',
        lignes: cultes.length,
        extras: [
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const _BureauQrPresencePage(),
              ),
            ),
            icon: const Icon(Icons.qr_code_2_rounded, size: 16),
            label: const Text('QR présence'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
        onNouveau: () => _formulaireCulte(etat),
        nouveauLibelle: 'Nouveau',
      ),
      _tableauDense(
        colonnes: const [
          ('Culte', 5),
          ('Début', 3),
          ('Fin', 2),
          ('Lieu', 3),
          ('Dirigeant', 3),
          ('Présents', 2),
        ],
        lignes:
            cultes
                .map(
                  (c) => [
                    c.titre,
                    _dateHeure(c.debut),
                    _heure(c.fin),
                    c.lieu,
                    c.dirigeant,
                    c.presents < 0 ? '—' : '${c.presents}',
                  ],
                )
                .toList(),
        onLigne: (i) => _presencesCulte(etat, cultes[i]),
        actions: [
          for (final c in cultes)
            (_) => Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Présences',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.how_to_reg_rounded, size: 17),
                  onPressed: () => _presencesCulte(etat, c),
                ),
                IconButton(
                  tooltip: 'Modifier',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  onPressed: () => _formulaireCulte(etat, c),
                ),
                IconButton(
                  tooltip: 'Imprimer les présences',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.print_rounded, size: 17),
                  onPressed: () => _imprimerPresences(etat, c),
                ),
              ],
            ),
        ],
      ),
      rail: _panneau(
        'Prochain culte',
        enfant: _tableauLignes(
          prochain.isEmpty
              ? const [BureauLigne('Aucun culte à venir')]
              : [
                BureauLigne('Prochain', '', prochain.first.titre),
                BureauLigne('Date', '', _dateHeure(prochain.first.debut)),
                BureauLigne('Fin', '', _heure(prochain.first.fin)),
                BureauLigne('Lieu', '', prochain.first.lieu),
                BureauLigne('Dirigeant', '', prochain.first.dirigeant),
                BureauLigne(
                  'Présences du mois',
                  '',
                  _nombre(_donnees.presencesMois),
                ),
              ],
          colonnes: const ['Culte', '', 'Valeur'],
        ),
      ),
    );
  }

  String _isoChamp(String date, String heure) =>
      '${date.trim()}T${heure.trim()}';

  Future<void> _formulaireCulte(AppState etat, [BureauCulte? c]) async {
    final maintenant = DateTime.now().add(const Duration(days: 1));
    String deux(int v) => v.toString().padLeft(2, '0');
    final dateDefaut = c?.dateDebut ?? maintenant;
    final titre = TextEditingController(text: c?.titre ?? '');
    final date = TextEditingController(
      text:
          '${dateDefaut.year}-${deux(dateDefaut.month)}-${deux(dateDefaut.day)}',
    );
    final debut = TextEditingController(
      text: c == null ? '09:00' : _heure(c.debut),
    );
    final fin = TextEditingController(
      text: c == null || c.fin.isEmpty ? '11:00' : _heure(c.fin),
    );
    final lieu = TextEditingController(text: c?.lieu ?? '');
    final dirigeant = TextEditingController(text: c?.dirigeant ?? '');
    final orateur = TextEditingController(text: c?.orateur ?? '');
    final theme = TextEditingController(text: c?.theme ?? '');
    final motif = TextEditingController();
    final autosave = BureauAutosave('culte_${c?.id ?? 'nouveau'}', {
      'titre': titre,
      'date': date,
      'debut': debut,
      'fin': fin,
      'lieu': lieu,
      'dirigeant': dirigeant,
      'orateur': orateur,
      'theme': theme,
      'motif': motif,
    });
    await autosave.demarrer();
    if (!mounted) return;
    final ok = await _dialogueFormulaire(
      c == null ? 'Nouveau culte' : 'Modifier · ${c.titre}',
      [
        _champ(titre, 'Titre', requis: true),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: _champ(date, 'Date AAAA-MM-JJ', requis: true),
            ),
            const SizedBox(width: 12),
            Expanded(child: _champ(debut, 'Début HH:MM', requis: true)),
            const SizedBox(width: 12),
            Expanded(child: _champ(fin, 'Fin HH:MM', requis: true)),
          ],
        ),
        Row(
          children: [
            Expanded(child: _champ(lieu, 'Lieu')),
            const SizedBox(width: 12),
            Expanded(child: _champ(dirigeant, 'Dirigeant')),
          ],
        ),
        Row(
          children: [
            Expanded(child: _champ(orateur, 'Orateur')),
            const SizedBox(width: 12),
            Expanded(child: _champ(theme, 'Thème')),
          ],
        ),
        if (c != null) _champ(motif, 'Motif de la correction'),
      ],
    );
    if (!ok || titre.text.trim().isEmpty || _source2 == null) return;
    final debutIso = _isoChamp(date.text, debut.text);
    final finIso = _isoChamp(date.text, fin.text);
    final dDebut = DateTime.tryParse(debutIso);
    final dFin = DateTime.tryParse(finIso);
    if (dDebut == null || dFin == null || !dFin.isAfter(dDebut)) {
      await _erreur(const ApiException('Heure de fin après le début requise.'));
      return;
    }
    // Conflits serveur, repli local hors ligne.
    var conflits = await _source2!.conflitsCulte(
      etat,
      debut: debutIso,
      fin: finIso,
      lieu: lieu.text.trim(),
      dirigeant: dirigeant.text.trim(),
      exclureId: c?.id,
    );
    if (conflits.isEmpty) {
      conflits = [
        for (final autre in _donnees.cultesLot2)
          if (autre.id != c?.id &&
              raisonsConflitCulte(
                debut: dDebut,
                fin: dFin,
                autre: autre,
                lieu: lieu.text.trim(),
                dirigeant: dirigeant.text.trim(),
              ).isNotEmpty)
            '${autre.titre} · ${_dateHeure(autre.debut)}',
      ];
    }
    if (conflits.isNotEmpty && mounted) {
      final garder = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Conflit de programmation'),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final x in conflits) Text(x)],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Corriger'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Garder quand même'),
                ),
              ],
            ),
      );
      if (garder != true) return;
    }
    try {
      final r = await _source2!.sauverCulte(
        etat,
        id: c?.id,
        titre: titre.text.trim(),
        debut: debutIso,
        fin: finIso,
        lieu: lieu.text.trim(),
        dirigeant: dirigeant.text.trim(),
        orateur: orateur.text.trim(),
        theme: theme.text.trim(),
        motif: motif.text.trim(),
        avant: c == null ? '' : '${c.debut} → ${c.fin} · ${c.lieu}',
      );
      await autosave.effacer();
      await _apresEcriture(r, c == null ? 'Culte créé' : 'Culte modifié');
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _presencesCulte(AppState etat, BureauCulte c) async {
    if (_source2 == null) return;
    var presences = await _source2!.presencesCulte(etat, c.id);
    if (!mounted) return;
    final matricule = TextEditingController();
    await showDialog<void>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder: (context, setLocal) {
              final parMembre = {for (final p in presences) p.membreId: p};
              return AlertDialog(
                title: Text('Présences · ${c.titre}'),
                content: SizedBox(
                  width: 640,
                  height: 520,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: matricule,
                              autofocus: true,
                              decoration: const InputDecoration(
                                labelText: 'Matricule ou QR scanné',
                                prefixIcon: Icon(
                                  Icons.qr_code_scanner_rounded,
                                  size: 17,
                                ),
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              onSubmitted: (v) async {
                                final code = v.trim().toUpperCase();
                                if (code.isEmpty) return;
                                try {
                                  await _source2!.pointerPresence(
                                    etat,
                                    culteId: c.id,
                                    matricule: code,
                                  );
                                  matricule.clear();
                                  presences = await _source2!.presencesCulte(
                                    etat,
                                    c.id,
                                  );
                                  setLocal(() {});
                                } catch (e) {
                                  await _erreur(e);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${presences.where((p) => p.statut == 'present').length} présents',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _donnees.membresLot2.length,
                          itemBuilder: (_, i) {
                            final m = _donnees.membresLot2[i];
                            final p = parMembre[m.id];
                            return Container(
                              height: 34,
                              color:
                                  i.isOdd
                                      ? BureauCouleurs.fondDoux
                                      : Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      m.nom,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      m.matricule,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  for (final s in const [
                                    ('present', 'Présent'),
                                    ('absent', 'Absent'),
                                    ('excuse', 'Excusé'),
                                  ])
                                    Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: ChoiceChip(
                                        label: Text(
                                          s.$2,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                          ),
                                        ),
                                        selected: p?.statut == s.$1,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) async {
                                          try {
                                            await _source2!.pointerPresence(
                                              etat,
                                              culteId: c.id,
                                              membreId: m.id,
                                              statut: s.$1,
                                            );
                                            presences = await _source2!
                                                .presencesCulte(etat, c.id);
                                            setLocal(() {});
                                          } catch (e) {
                                            await _erreur(e);
                                          }
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _imprimerPresences(etat, c, presences);
                    },
                    child: const Text('Imprimer'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Terminer'),
                  ),
                ],
              );
            },
          ),
    );
    await _charger();
  }

  Future<void> _imprimerPresences(
    AppState etat,
    BureauCulte c, [
    List<BureauPresence>? connues,
  ]) async {
    final presences =
        connues ??
        await _source2?.presencesCulte(etat, c.id) ??
        const <BureauPresence>[];
    final parMembre = {for (final p in presences) p.membreId: p};
    await _imprimerListe(
      etat,
      'Présences · ${c.titre}',
      const ['Membre', 'Matricule', 'Statut', 'Mode'],
      _donnees.membresLot2.map((m) {
        final p = parMembre[m.id];
        return [
          m.nom,
          m.matricule,
          switch (p?.statut) {
            'present' => 'Présent',
            'absent' => 'Absent',
            'excuse' => 'Excusé',
            _ => 'Non pointé',
          },
          p?.mode ?? '',
        ];
      }).toList(),
    );
  }

  Widget _pageVisiteurs(AppState etat, double marge) {
    final f = normaliserRecherche(_filtreModule);
    final visiteurs =
        _donnees.visiteursLot2
            .where(
              (v) =>
                  f.isEmpty ||
                  normaliserRecherche(
                    '${v.nom} ${v.habitation} ${v.telephone}',
                  ).contains(f),
            )
            .toList();
    final aSuivre =
        _donnees.visiteursLot2
            .where((v) => v.suivi != 'aucun' && v.statut != 'devenu_membre')
            .length;
    final nonSalues = _donnees.visiteursLot2.where((v) => !v.salue).length;
    return _coquillePage(
      etat,
      marge,
      'Visiteurs',
      _donnees.visiteursLot2.length,
      _barreOutils(
        hint: 'Nom, habitation, téléphone…',
        lignes: visiteurs.length,
        onNouveau: () => _formulaireVisiteur(etat),
        nouveauLibelle: 'Nouveau',
        onImprimer:
            () => _imprimerListe(
              etat,
              'Visiteurs',
              const ['Visiteur', 'Venue', 'Habitation', 'Suivi'],
              visiteurs
                  .map(
                    (v) => [v.nom, _dateHeure(v.venue), v.habitation, v.suivi],
                  )
                  .toList(),
            ),
      ),
      _tableauDense(
        colonnes: const [
          ('Visiteur', 5),
          ('Venue', 3),
          ('Habitation', 4),
          ('Téléphone', 3),
          ('Salué', 2),
          ('Suivi', 2),
          ('Responsable', 3),
        ],
        lignes:
            visiteurs
                .map(
                  (v) => [
                    v.nom,
                    _dateHeure(v.venue),
                    v.habitation,
                    v.telephone,
                    v.salue ? 'Oui' : 'Non',
                    v.suivi,
                    _nomMembre(v.responsableId),
                  ],
                )
                .toList(),
        onLigne: (i) => _formulaireVisiteur(etat, visiteurs[i]),
        actions: [
          for (final v in visiteurs)
            (_) => Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Suivi',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  onPressed: () => _formulaireVisiteur(etat, v),
                ),
                if (v.statut != 'devenu_membre')
                  IconButton(
                    tooltip: 'Devenir membre, accord requis',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                    onPressed: () => _visiteurMembre(etat, v),
                  ),
              ],
            ),
        ],
      ),
      rail: _panneau(
        'Accueil',
        enfant: _tableauLignes(
          [
            BureauLigne('À saluer', '', _nombre(nonSalues)),
            BureauLigne('Suivis ouverts', '', _nombre(aSuivre)),
            BureauLigne(
              'Devenus membres',
              '',
              _nombre(
                _donnees.visiteursLot2
                    .where((v) => v.statut == 'devenu_membre')
                    .length,
              ),
            ),
          ],
          colonnes: const ['Indicateur', '', 'Valeur'],
        ),
      ),
    );
  }

  Future<void> _formulaireVisiteur(AppState etat, [BureauVisiteur? v]) async {
    final nom = TextEditingController(text: v?.nom ?? '');
    final tel = TextEditingController(text: v?.telephone ?? '');
    final habitation = TextEditingController(text: v?.habitation ?? '');
    final autosave = BureauAutosave('visiteur_${v?.id ?? 'nouveau'}', {
      'nom': nom,
      'tel': tel,
      'habitation': habitation,
    });
    await autosave.demarrer();
    if (!mounted) return;
    var salue = v?.salue ?? false;
    var suivi = v?.suivi ?? 'aucun';
    var responsableId = v?.responsableId ?? '';
    var culteId = v?.culteId ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setLocal) => AlertDialog(
                  title: Text(
                    v == null ? 'Première visite' : 'Visiteur · ${v.nom}',
                  ),
                  content: SizedBox(
                    width: 520,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _champ(nom, 'Nom', requis: true),
                          Row(
                            children: [
                              Expanded(child: _champ(tel, 'Contact')),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _champ(habitation, "Lieu d'habitation"),
                              ),
                            ],
                          ),
                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Salué à l’accueil'),
                            value: salue,
                            onChanged: (x) => setLocal(() => salue = x),
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: suivi,
                            decoration: const InputDecoration(
                              labelText: 'Suivi',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'aucun',
                                child: Text('Aucun'),
                              ),
                              DropdownMenuItem(
                                value: 'appel',
                                child: Text('Appel'),
                              ),
                              DropdownMenuItem(
                                value: 'message',
                                child: Text('Message'),
                              ),
                              DropdownMenuItem(
                                value: 'visite',
                                child: Text('Visite'),
                              ),
                            ],
                            onChanged:
                                (x) => setLocal(() => suivi = x ?? suivi),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue:
                                responsableId.isEmpty ? null : responsableId,
                            decoration: const InputDecoration(
                              labelText: 'Responsable du suivi',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('À nommer'),
                              ),
                              for (final m in _donnees.membresLot2.take(300))
                                DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.nom),
                                ),
                            ],
                            onChanged:
                                (x) => setLocal(() => responsableId = x ?? ''),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: culteId.isEmpty ? null : culteId,
                            decoration: const InputDecoration(
                              labelText: 'Culte de venue',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Aucun'),
                              ),
                              for (final c in _donnees.cultesLot2.take(60))
                                DropdownMenuItem(
                                  value: c.id,
                                  child: Text(
                                    '${c.titre} · ${_dateHeure(c.debut)}',
                                  ),
                                ),
                            ],
                            onChanged: (x) => setLocal(() => culteId = x ?? ''),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || nom.text.trim().isEmpty || _source2 == null) return;
    try {
      final r = await _source2!.sauverVisiteur(
        etat,
        id: v?.id,
        nom: nom.text.trim(),
        telephone: tel.text.trim(),
        habitation: habitation.text.trim(),
        salue: salue,
        suivi: suivi,
        responsableId: responsableId,
        culteId: culteId,
      );
      await autosave.effacer();
      await _apresEcriture(
        r,
        v == null ? 'Visiteur enregistré' : 'Suivi enregistré',
      );
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _visiteurMembre(AppState etat, BureauVisiteur v) async {
    var accord = false;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setLocal) => AlertDialog(
                  title: Text('Devenir membre · ${v.nom}'),
                  content: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Accord explicite du visiteur'),
                    value: accord,
                    onChanged: (x) => setLocal(() => accord = x ?? false),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          accord ? () => Navigator.pop(context, true) : null,
                      child: const Text('Créer le membre'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || _source2 == null) return;
    try {
      final r = await _source2!.visiteurDevientMembre(etat, v, accord: accord);
      await _apresEcriture(r, 'Membre créé');
    } catch (e) {
      await _erreur(e);
    }
  }

  /// Dialogue imprimante du système, PDF déjà produit.
  /// Échec ou annulation, enregistrement PDF reste le repli.
  Future<void> _imprimerPdfBureau(String nom, Uint8List octets) async {
    try {
      final ok = await imprimerPdfDirect(nom: nom, octets: octets);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Impression envoyée à l’imprimante'
                : 'Impression annulée, PDF toujours enregistrable',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impression impossible sur cet ordinateur. '
            'Enregistrez le PDF.',
          ),
        ),
      );
    }
  }

  /// Choix direct, imprimer ou enregistrer le même PDF.
  Future<void> _choisirImprimerOuEnregistrer(
    String nom,
    Uint8List octets,
  ) async {
    final choix = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(nom),
            content: const Text('Imprimer directement ou enregistrer le PDF.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, 'enregistrer'),
                icon: const Icon(Icons.save_alt_rounded, size: 16),
                label: const Text('Enregistrer le PDF'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, 'imprimer'),
                icon: const Icon(Icons.print_rounded, size: 16),
                label: const Text('Imprimer'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'imprimer') {
      await _imprimerPdfBureau(nom, octets);
    } else {
      await _enregistrerFichier(nom, octets, 'pdf');
    }
  }

  /// Aperçu feuille A4, impression directe système ou
  /// enregistrement PDF en repli, même document.
  Future<void> _imprimerListe(
    AppState etat,
    String titre,
    List<String> colonnes,
    List<List<String>> lignes,
  ) async {
    final sousTitre =
        '${etat.church?.nomAffiche ?? ''} · $_dateCourte · ${lignes.length} lignes';
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(titre),
            content: SizedBox(
              width: 680,
              height: 560,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      sousTitre,
                      style: const TextStyle(
                        fontSize: 12,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: _tableauDense(
                        colonnes: [for (final c in colonnes) (c, 3)],
                        lignes: lignes,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final pdf = pdfListeBureau(
                    titre: titre,
                    sousTitre: sousTitre,
                    colonnes: colonnes,
                    lignes: lignes,
                  );
                  final nomFichier =
                      '${normaliserRecherche(titre).replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.pdf';
                  final messager = ScaffoldMessenger.of(this.context);
                  try {
                    final chemin = await FilePicker.platform.saveFile(
                      dialogTitle: titre,
                      fileName: nomFichier,
                      type: FileType.custom,
                      allowedExtensions: const ['pdf'],
                      bytes: pdf,
                    );
                    if (context.mounted && chemin != null) {
                      Navigator.pop(context);
                      messager.showSnackBar(
                        const SnackBar(
                          content: Text('PDF enregistré, prêt à imprimer'),
                        ),
                      );
                    }
                  } catch (e) {
                    await _erreur(e);
                  }
                },
                icon: const Icon(Icons.save_alt_rounded, size: 16),
                label: const Text('Enregistrer le PDF'),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final pdf = pdfListeBureau(
                    titre: titre,
                    sousTitre: sousTitre,
                    colonnes: colonnes,
                    lignes: lignes,
                  );
                  Navigator.pop(context);
                  await _imprimerPdfBureau(titre, pdf);
                },
                icon: const Icon(Icons.print_rounded, size: 16),
                label: const Text('Imprimer'),
              ),
            ],
          ),
    );
  }

  Future<void> _nouveauLot2(BureauModule module) async {
    _ouvrir(module);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted || _source2 == null) return;
    final etat = context.read<AppState>();
    switch (module) {
      case BureauModule.membres:
        await _formulaireMembre(etat);
      case BureauModule.cultes:
        await _formulaireCulte(etat);
      case BureauModule.visiteurs:
        await _formulaireVisiteur(etat);
      case BureauModule.departements:
        await _formulaireGroupe(etat, BureauGroupeType.departement);
      default:
        break;
    }
  }
}
