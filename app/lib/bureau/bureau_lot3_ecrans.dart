part of 'bureau_app.dart';

/// Lot 3, comptabilité et rapports bureau.
/// Même interface mère et tutelle, accès seuls différents.
/// Argent sur le compte marchand de l’église, jamais détenu
/// par la plateforme. Total présenté avant tout enregistrement.
extension _Lot3Ecrans on _BureauCoquilleState {
  BureauSourceLot3? get _source3 =>
      widget.source is BureauSourceLot3
          ? widget.source as BureauSourceLot3
          : null;

  bool get _moduleLot3 => const {
    BureauModule.comptabilite,
    BureauModule.rapports,
  }.contains(_module);

  static const _moisCourts = [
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

  BureauFinances get _fin => _donnees.finances;

  /// Mois réels seulement, écritures présentes l’année choisie.
  List<int> get _moisReels {
    final mois =
        <int>{
            for (final e in _fin.ecritures)
              if (e.dateParsed?.year == _anneeSel) e.dateParsed!.month,
          }.toList()
          ..sort();
    return mois;
  }

  String _libelleModeleRapport(AppState etat) {
    return RapportVerrouilleMaquette.nomCourtModele(
      etat.church?.paysRapportIso,
      etat.church?.modeleFinancier,
    );
  }

  int get _anneeSel => _anneeFinances ?? _maintenant.year;
  int get _anneeRapportSel =>
      _anneeRapport ?? _fin.sycebnl?.annee ?? _maintenant.year;

  String _montant(AppState etat, int valeur) =>
      formatMontant(valeur, etat.devise);

  String _dateCourteEcriture(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${d.day} ${_moisCourts[d.month - 1]} ${d.year}';
  }

  Widget _pageLot3(AppState etat, double marge, double rail) =>
      _module == BureauModule.rapports
          ? _pageRapports(etat, marge, rail)
          : _pageComptabilite(etat, marge, rail);

  List<BureauEcritureComptable> _ecrituresOnglet() {
    final periode = filtrerEcritures(
      _fin.ecritures,
      annee: _anneeSel,
      mois: _moisFinances,
    );
    final f = normaliserRecherche(_filtreModule);
    bool cherche(BureauEcritureComptable e) =>
        f.isEmpty ||
        normaliserRecherche(
          '${e.libelle} ${e.detail} ${e.typeLabel} ${e.membre} '
          '${e.matricule} ${e.recu} ${e.reference} ${e.statutLabel}',
        ).contains(f);
    return periode.where((e) {
      if (!cherche(e)) return false;
      return switch (_ongletLot3) {
        1 => e.origine == 'contribution' && e.montantSigne > 0,
        2 => e.montantSigne < 0 && e.origine != 'caisse',
        3 => e.origine == 'caisse',
        _ => e.origine != 'caisse',
      };
    }).toList();
  }

  String _variation(int actuel, int precedent, int nombrePrecedent) {
    if (nombrePrecedent == 0) return '';
    final v = pourcentageVariation(actuel, precedent);
    if (v == null) return '';
    final signe = v > 0 ? '+' : '';
    return '$signe${v.round()} % vs préc.';
  }

  Widget _pageComptabilite(AppState etat, double marge, double rail) {
    final comparaison = comparaisonPeriode(
      _fin.ecritures,
      annee: _anneeSel,
      mois: _moisFinances,
    );
    final totaux = comparaison.actuel;
    final precedent = comparaison.precedent;
    final periodeLibelle =
        _moisFinances == 0
            ? '$_anneeSel'
            : '${_moisCourts[_moisFinances - 1]} $_anneeSel';
    final onglets = [
      'Journal',
      'Recettes',
      'Dépenses',
      'Caisse',
      'Cotisations',
      'Objectifs',
      'Banque',
      'Rapports ${_libelleModeleRapport(etat)}',
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entetePage(
            etat,
            'Comptabilité',
            periode:
                '${_donnees.horsLigne ? 'Hors ligne · cache' : 'En ligne'} · $periodeLibelle',
            actions: [
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  _nombre(_fin.aValider),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 84,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _celluleChiffre((
                    Icons.trending_up_rounded,
                    _montant(etat, totaux.recettes),
                    'Recettes',
                    _variation(
                      totaux.recettes,
                      precedent.recettes,
                      precedent.nombre,
                    ),
                    () => _maj(() => _ongletLot3 = 1),
                  )),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _celluleChiffre((
                    Icons.trending_down_rounded,
                    _montant(etat, totaux.depenses),
                    'Dépenses',
                    _variation(
                      totaux.depenses,
                      precedent.depenses,
                      precedent.nombre,
                    ),
                    () => _maj(() => _ongletLot3 = 2),
                  )),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _celluleChiffre((
                    Icons.payments_rounded,
                    _fin.caisse == null
                        ? '-'
                        : _montant(etat, _fin.caisse!.solde),
                    'Caisse',
                    _fin.caisse == null
                        ? ''
                        : '${_nombre(_fin.caisse!.mouvements)} mouvements',
                    () => _maj(() => _ongletLot3 = 3),
                  )),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _celluleChiffre((
                    Icons.rule_rounded,
                    _nombre(_fin.aValider),
                    'Écarts',
                    'à valider · solde ${_montant(etat, totaux.solde)}',
                    () => _maj(() => _ongletLot3 = 0),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ongletsLot3(onglets),
                        const Divider(height: 1, color: BureauCouleurs.bordure),
                        _outilsComptabilite(etat),
                        const Divider(height: 1, color: BureauCouleurs.bordure),
                        if (_ongletLot3 == 0) ...[
                          SizedBox(height: 148, child: _graphiqueMois(etat)),
                          const Divider(
                            height: 1,
                            color: BureauCouleurs.bordure,
                          ),
                        ],
                        Expanded(child: _tableauOnglet(etat)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(width: rail, child: _railFinances(etat, totaux)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ongletsLot3(List<String> onglets) {
    return SizedBox(
      height: 38,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const SizedBox(width: 8),
            for (var i = 0; i < onglets.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: TextButton(
                  onPressed: () => _maj(() => _ongletLot3 = i),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor:
                        _ongletLot3 == i
                            ? BureauCouleurs.bleuDoux
                            : Colors.transparent,
                    foregroundColor:
                        _ongletLot3 == i
                            ? BureauCouleurs.bleuFonce
                            : BureauCouleurs.attenue,
                  ),
                  child: Text(
                    onglets[i],
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chipChoix(String libelle, bool choisi, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(libelle, style: const TextStyle(fontSize: 12)),
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        padding: EdgeInsets.zero,
        selected: choisi,
        backgroundColor: Colors.white,
        selectedColor: BureauCouleurs.bleuDoux,
        checkmarkColor: BureauCouleurs.bleuFonce,
        side: const BorderSide(color: BureauCouleurs.bordure),
        labelStyle: TextStyle(
          color: choisi ? BureauCouleurs.bleuFonce : BureauCouleurs.texte,
          fontWeight: choisi ? FontWeight.w700 : FontWeight.w500,
        ),
        visualDensity: VisualDensity.compact,
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _outilsComptabilite(AppState etat) {
    final annees = anneesDisponibles(
      _fin.ecritures,
      anneeCourante: _maintenant.year,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 104,
                height: 32,
                child: TextField(
                  onChanged: (v) => _maj(() => _filtreModule = v),
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'Recherche…',
                    prefixIcon: Icon(Icons.search_rounded, size: 17),
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              for (final a in annees)
                _chipChoix(
                  '$a',
                  _anneeSel == a,
                  () => _maj(() => _anneeFinances = a),
                ),
              const Expanded(child: SizedBox()),
              OutlinedButton.icon(
                onPressed: () => _exporterCsv(etat),
                icon: const Icon(Icons.table_view_rounded, size: 16),
                label: const Text('CSV'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: BureauCouleurs.bleuFonce,
                  side: const BorderSide(color: BureauCouleurs.bordure),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _imprimerEcritures(etat),
                icon: const Icon(Icons.print_rounded, size: 16),
                label: const Text('PDF'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: BureauCouleurs.bleuFonce,
                  side: const BorderSide(color: BureauCouleurs.bordure),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
              if (etat.canManageFinances) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () {
                    if (_ongletLot3 == 5) {
                      _formulaireObjectif(etat);
                    } else {
                      _formulaireEcriture(
                        etat,
                        typeInitial: switch (_ongletLot3) {
                          2 => 'depense',
                          3 => 'entree',
                          4 => 'cotisation',
                          _ => 'offrande',
                        },
                      );
                    }
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(switch (_ongletLot3) {
                    1 => 'Nouvelle recette',
                    2 => 'Nouvelle dépense',
                    3 => 'Mouvement caisse',
                    4 => 'Enregistrer cotisation',
                    5 => 'Nouvel objectif',
                    _ => 'Nouvelle écriture',
                  }),
                  style: FilledButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleu,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chipChoix(
                        'Tous les mois',
                        _moisFinances == 0,
                        () => _maj(() => _moisFinances = 0),
                      ),
                      for (final m in _moisReels)
                        _chipChoix(
                          _moisCourts[m - 1],
                          _moisFinances == m,
                          () => _maj(() => _moisFinances = m),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed:
                    etat.canReadFinances
                        ? () => ouvrirComptabiliteMondiale(
                          context,
                          api: etat.api,
                          peutEcrire: etat.canManageFinances,
                        )
                        : null,
                icon: const Icon(Icons.public_rounded, size: 16),
                label: const Text('Comptabilité mondiale'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: BureauCouleurs.bleuFonce,
                  side: const BorderSide(color: BureauCouleurs.bordure),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Barres réelles par mois, recettes et dépenses de l’année.
  Widget _graphiqueMois(AppState etat) {
    final mois = totauxParMois(_fin.ecritures, _anneeSel);
    var max = 1;
    for (final t in mois) {
      if (t.recettes > max) max = t.recettes;
      if (t.depenses > max) max = t.depenses;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Par mois · $_anneeSel',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 16),
              const Icon(Icons.circle, size: 8, color: BureauCouleurs.bleu),
              const SizedBox(width: 5),
              const Text('Recettes', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 12),
              const Icon(
                Icons.circle,
                size: 8,
                color: BureauCouleurs.bleuClair,
              ),
              const SizedBox(width: 5),
              const Text('Dépenses', style: TextStyle(fontSize: 12)),
              const Expanded(child: SizedBox()),
              Text(
                _montant(etat, mois.fold(0, (s, t) => s + t.solde)),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final m in _moisReels.map((x) => x - 1))
                  Expanded(
                    child: InkWell(
                      onTap: () => _maj(() => _moisFinances = m + 1),
                      child: LayoutBuilder(
                        builder: (context, contraintes) {
                          final hauteur = contraintes.maxHeight - 22;
                          double barre(int v) => (hauteur * v / max).clamp(
                            v == 0 ? 2.0 : 5.0,
                            hauteur,
                          );
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Container(
                                    width: 13,
                                    height: barre(mois[m].recettes),
                                    decoration: BoxDecoration(
                                      color:
                                          _moisFinances == m + 1
                                              ? BureauCouleurs.bleuFonce
                                              : BureauCouleurs.bleu,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Container(
                                    width: 13,
                                    height: barre(mois[m].depenses),
                                    decoration: const BoxDecoration(
                                      color: BureauCouleurs.bleuClair,
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                _moisCourts[m],
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight:
                                      _moisFinances == m + 1
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                  color: BureauCouleurs.attenue,
                                ),
                              ),
                            ],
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
    );
  }

  Widget _tableauOnglet(AppState etat) {
    if (_ongletLot3 == 6) {
      final banque =
          _fin.ecritures
              .where(
                (e) =>
                    normaliserRecherche(
                      '${e.canal} ${e.detail}',
                    ).contains('banque') ||
                    normaliserRecherche(e.canal).contains('virement'),
              )
              .toList();
      return _tableauDense(
        colonnes: const [
          ('Écriture banque', 5),
          ('Canal', 3),
          ('Statut', 3),
          ('Montant', 3),
        ],
        colonnesDroite: const {3},
        lignes: [
          for (final e in banque)
            [e.libelle, e.canal, e.statutLabel, _montant(etat, e.montantSigne)],
        ],
      );
    }
    if (_ongletLot3 == 7) {
      final resume = _fin.sycebnl;
      return _tableauDense(
        colonnes: [
          ('État ${_libelleModeleRapport(etat)}', 5),
          ('Poste', 5),
          ('Montant', 3),
        ],
        colonnesDroite: const {2},
        lignes:
            resume == null
                ? const []
                : [
                  for (final l in _lignesSycebnl(resume))
                    [l.$1, l.$2, _montant(etat, l.$3)],
                ],
        onLigne: (_) => _ouvrir(BureauModule.rapports),
      );
    }
    if (_ongletLot3 == 4) {
      final f = normaliserRecherche(_filtreModule);
      final lignes =
          _fin.cotisations
              .where(
                (c) =>
                    f.isEmpty ||
                    normaliserRecherche(
                      '${c.membre} ${c.matricule} ${c.statutLabel}',
                    ).contains(f),
              )
              .toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 34,
            color: BureauCouleurs.fondDoux,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.centerLeft,
            child: Text(
              [
                if (_fin.cotisationPeriode.isNotEmpty)
                  'Période ${_fin.cotisationPeriode}',
                if (_fin.cotisationMontant != null)
                  _montant(etat, _fin.cotisationMontant!),
                if (_fin.cotisationPeriodicite.isNotEmpty)
                  _fin.cotisationPeriodicite == 'annuelle'
                      ? 'Annuelle'
                      : 'Mensuelle',
                '${_nombre(lignes.length)} membres',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: BureauCouleurs.attenue,
              ),
            ),
          ),
          Expanded(
            child: _tableauDense(
              colonnes: const [
                ('Membre', 5),
                ('Matricule', 3),
                ('Dû', 3),
                ('Payé', 3),
                ('Reste', 3),
                ('Statut', 2),
              ],
              lignes: [
                for (final c in lignes)
                  [
                    c.membre,
                    c.matricule,
                    _montant(etat, c.du),
                    _montant(etat, c.paye),
                    _montant(etat, c.reste),
                    c.statutLabel,
                  ],
              ],
            ),
          ),
        ],
      );
    }
    if (_ongletLot3 == 5) {
      final f = normaliserRecherche(_filtreModule);
      final lignes =
          _fin.objectifs
              .where(
                (o) =>
                    f.isEmpty ||
                    normaliserRecherche(
                      '${o.nom} ${o.statutLabel}',
                    ).contains(f),
              )
              .toList();
      return _tableauDense(
        colonnes: const [
          ('Objectif', 5),
          ('Collecté', 3),
          ('Cible', 3),
          ('Reste', 3),
          ('Progression', 2),
          ('Statut', 2),
          ('Fin', 3),
        ],
        lignes: [
          for (final o in lignes)
            [
              o.nom,
              _montant(etat, o.collecte),
              _montant(etat, o.objectif),
              _montant(etat, o.reste),
              '${o.pourcentage} %',
              o.statutLabel,
              _dateCourteEcriture(o.fin),
            ],
        ],
      );
    }
    final ecritures = _ecrituresOnglet();
    return _tableauDense(
      colonnes: const [
        ('Date', 6),
        ('Libellé', 10),
        ('Type', 6),
        ('Membre', 8),
        ('Canal', 8),
        ('Statut', 6),
        ('Montant', 8),
      ],
      lignes: [
        for (final e in ecritures)
          [
            e.dateParsed == null
                ? e.date
                : '${e.dateParsed!.day} ${_moisCourts[e.dateParsed!.month - 1]}',
            e.libelle,
            e.typeLabel,
            e.membre.isEmpty ? e.matricule : e.membre,
            e.canalLabel,
            e.statutLabel,
            _montant(etat, e.montantSigne),
          ],
      ],
      actions: [for (final e in ecritures) (_) => _actionsEcriture(etat, e)],
    );
  }

  Widget _actionsEcriture(AppState etat, BureauEcritureComptable e) {
    final boutons = <Widget>[];
    if (etat.canManageFinances && e.aValider) {
      boutons.add(
        IconButton(
          tooltip: 'Valider',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          style: IconButton.styleFrom(minimumSize: const Size(32, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          padding: EdgeInsets.zero,
          onPressed: () => _validerEcriture(etat, e, refuser: false),
          icon: const Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: BureauCouleurs.vert,
          ),
        ),
      );
      boutons.add(
        IconButton(
          tooltip: 'Refuser',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          style: IconButton.styleFrom(minimumSize: const Size(32, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          padding: EdgeInsets.zero,
          onPressed: () => _validerEcriture(etat, e, refuser: true),
          icon: const Icon(
            Icons.cancel_rounded,
            size: 18,
            color: BureauCouleurs.rouge,
          ),
        ),
      );
    }
    if (e.origine == 'contribution' && e.statut == 'confirme') {
      boutons.add(
        IconButton(
          tooltip: 'Reçu PDF',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          style: IconButton.styleFrom(minimumSize: const Size(32, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          padding: EdgeInsets.zero,
          onPressed: () => _telechargerRecu(etat, e),
          icon: const Icon(
            Icons.receipt_long_rounded,
            size: 18,
            color: BureauCouleurs.bleu,
          ),
        ),
      );
    }
    return Row(mainAxisAlignment: MainAxisAlignment.end, children: boutons);
  }

  /// Rail droit, résumé période et validations en attente.
  Widget _railFinances(AppState etat, BureauTotaux totaux) {
    final resteCotisations = _fin.cotisations.fold(0, (s, c) => s + c.reste);
    final collecte = _fin.objectifs.fold(0, (s, o) => s + o.collecte);
    final attente = _fin.ecritures.where((e) => e.aValider).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 6,
          child: _panneau(
            'Résumé',
            enfant: _tableauDense(
              colonnes: const [('Indicateur', 5), ('Valeur', 4)],
              colonnesDroite: const {1},
              lignes: [
                ['Recettes', _montant(etat, totaux.recettes)],
                ['Dépenses', _montant(etat, totaux.depenses)],
                ['Solde', _montant(etat, totaux.solde)],
                [
                  'Caisse',
                  _fin.caisse == null
                      ? '-'
                      : _montant(etat, _fin.caisse!.solde),
                ],
                ['Cotisations reste', _montant(etat, resteCotisations)],
                ['Objectifs collecté', _montant(etat, collecte)],
                ['Écritures', '${_fin.ecritures.length}'],
                ['À valider', '${attente.length}'],
                ['Objectifs nombre', '${_fin.objectifs.length}'],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          flex: 4,
          child: _panneau(
            'À traiter · validations',
            onOuvrir: () => _maj(() => _ongletLot3 = 0),
            enfant: _listeCompacte(
              [
                for (final e in attente)
                  BureauLigne(
                    e.libelle,
                    '${e.statutLabel} · ${_dateCourteEcriture(e.date)}',
                    _montant(etat, e.montantSigne),
                  ),
              ],
              vide: 'Aucune validation en attente.',
              alerte: true,
              onTap: () => _maj(() => _ongletLot3 = 0),
            ),
          ),
        ),
      ],
    );
  }

  String _statutSuivant(BureauEcritureComptable e, bool refuser) {
    if (e.origine == 'depense') {
      if (refuser) return 'refusee';
      return switch (e.statut) {
        'soumise' => 'validee_tresorier',
        'validee_tresorier' => 'validee_pasteur',
        _ => 'payee',
      };
    }
    return refuser ? 'annule' : 'confirme';
  }

  Future<void> _validerEcriture(
    AppState etat,
    BureauEcritureComptable e, {
    required bool refuser,
  }) async {
    if (_source3 == null) return;
    final statut = _statutSuivant(e, refuser);
    final ok = await _dialogueFormulaire(
      refuser ? 'Refuser · ${e.libelle}' : 'Valider · ${e.libelle}',
      [
        Text(
          'Total : ${_montant(etat, e.montantSigne.abs())}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          '${e.typeLabel} · ${e.statutLabel} · '
          '${_dateCourteEcriture(e.date)}',
          style: const TextStyle(color: BureauCouleurs.attenue),
        ),
        if (e.membre.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('${e.membre} · ${e.matricule}'),
        ],
      ],
      valider: refuser ? 'Refuser' : 'Valider',
    );
    if (!ok || !mounted) return;
    try {
      final r =
          e.origine == 'depense'
              ? await _source3!.statutDepense(etat, e, statut)
              : await _source3!.statutContribution(etat, e, statut);
      await _apresEcriture(
        r,
        refuser ? 'Écriture refusée' : 'Écriture validée',
      );
    } catch (err) {
      await _erreur(err);
    }
  }

  Future<void> _enregistrerFichier(
    String nom,
    Uint8List octets,
    String extension,
  ) async {
    try {
      final chemin = await FilePicker.platform.saveFile(
        dialogTitle: nom,
        fileName: nom,
        type: FileType.custom,
        allowedExtensions: [extension],
        bytes: octets,
      );
      if (mounted && chemin != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Fichier enregistré')));
      }
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _telechargerRecu(
    AppState etat,
    BureauEcritureComptable e,
  ) async {
    if (_source3 == null) return;
    try {
      final octets = await _source3!.recuPdf(etat, e.id);
      await _choisirImprimerOuEnregistrer(
        'recu-${e.recu.isEmpty ? e.id : e.recu}.pdf',
        octets,
      );
    } catch (err) {
      await _erreur(err);
    }
  }

  Future<void> _exporterCsv(AppState etat) async {
    final ecritures = filtrerEcritures(
      _fin.ecritures.where((e) => e.origine != 'caisse').toList(),
      annee: _anneeSel,
      mois: _moisFinances,
    );
    await _enregistrerFichier(
      'ecritures-$_anneeSel.csv',
      Uint8List.fromList(utf8.encode(csvEcritures(ecritures))),
      'csv',
    );
  }

  Future<void> _imprimerEcritures(AppState etat) async {
    final ecritures = _ecrituresOnglet();
    await _imprimerListe(
      etat,
      'Écritures $_anneeSel',
      const ['Date', 'Libellé', 'Statut', 'Montant'],
      [
        for (final e in ecritures)
          [
            e.dateParsed == null
                ? e.date
                : '${e.dateParsed!.day} ${_moisCourts[e.dateParsed!.month - 1]}',
            e.libelle,
            e.statutLabel,
            _montant(etat, e.montantSigne),
          ],
      ],
    );
  }

  BureauResumeSycebnl? get _resumeRapport {
    if (_sycebnlRapport?.annee == _anneeRapportSel) return _sycebnlRapport;
    if (_fin.sycebnl?.annee == _anneeRapportSel) return _fin.sycebnl;
    return null;
  }

  Future<void> _choisirAnneeRapport(AppState etat, int annee) async {
    _maj(() {
      _anneeRapport = annee;
      _sycebnlEnCours = _resumeRapport == null;
    });
    if (_resumeRapport != null || _source3 == null) {
      _maj(() => _sycebnlEnCours = false);
      return;
    }
    try {
      final resume = await _source3!.sycebnlAnnee(etat, annee);
      if (!mounted) return;
      _maj(() {
        _sycebnlRapport = resume;
        _sycebnlEnCours = false;
      });
    } catch (e) {
      if (mounted) _maj(() => _sycebnlEnCours = false);
      await _erreur(e);
    }
  }

  List<(String, String, int)> _lignesSycebnl(BureauResumeSycebnl r) => [
    ('Bilan', 'Actif immobilisé', r.actifImmobilise),
    ('Bilan', 'Actif circulant', r.actifCirculant),
    ('Bilan', 'Trésorerie actif', r.tresorerieActif),
    ('Bilan', 'Total actif', r.totalActif),
    ('Bilan', 'Fonds propres', r.fondsPropres),
    ('Bilan', 'Dettes', r.dettes),
    ('Bilan', 'Trésorerie passif', r.tresoreriePassif),
    ('Bilan', 'Total passif', r.totalPassif),
    ('Résultat', 'Produits exploitation', r.produitsExploitation),
    ('Résultat', 'Charges exploitation', r.chargesExploitation),
    ('Résultat', 'Produits financiers', r.produitsFinanciers),
    ('Résultat', 'Charges financières', r.chargesFinancieres),
    ('Résultat', 'Total produits', r.totalProduits),
    ('Résultat', 'Total charges', r.totalCharges),
    ('Résultat', 'Résultat exercice', r.resultat),
    ('Flux', 'Flux opérationnelles', r.fluxOperationnelles),
    ('Flux', 'Flux investissement', r.fluxInvestissement),
    ('Flux', 'Flux financement', r.fluxFinancement),
    ('Flux', 'Trésorerie ouverture', r.tresorerieOuverture),
    ('Flux', 'Trésorerie clôture', r.tresorerieActif),
    ('Flux', 'Variation trésorerie', r.variationTresorerie),
    ('Notes', 'Notes rédigées', r.notesRedigees),
    ('Notes', 'Montants rattachés', r.montantsRattaches),
  ];

  Widget _panneauDepotRapport(AppState etat) {
    final annee = _anneeRapportSel;
    return FutureBuilder<DepotRapport>(
      key: ValueKey('depot-$annee-$_depotRapportVersion'),
      future: etat.api.getDepotRapport(annee: annee),
      builder: (context, snap) {
        final d = snap.data;
        final nom =
            d?.nomCourt ??
            RapportVerrouilleMaquette.nomCourtModele(
              etat.church?.paysRapportIso,
              etat.church?.modeleFinancier,
            );
        final depose = d?.estDepose ?? false;
        final texte =
            snap.hasError
                ? 'Dépôt $nom, chargement impossible'
                : d == null
                ? 'Dépôt $nom, chargement'
                : depose
                ? 'Rapport déposé, ${d.suivi?.dateDepot ?? ''}'
                : d.echeance == null
                ? 'Dépôt $nom, fin exercice à indiquer'
                : 'Échéance ${d.echeance}, ${d.joursRestants} jours restants';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: _decorationPanneau(),
          child: Row(
            children: [
              Icon(
                depose ? Icons.check_circle_rounded : Icons.schedule_rounded,
                color: BureauCouleurs.bleu,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  texte,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              if (d != null && !depose && d.rappels.isNotEmpty)
                Text(
                  'Rappels ${d.rappels.join(', ')}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: BureauCouleurs.attenue,
                  ),
                ),
              const SizedBox(width: 10),
              if (!depose)
                FilledButton(
                  onPressed:
                      d == null ? null : () => _marquerRapportDepose(etat),
                  style: FilledButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleu,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Rapport déposé'),
                )
              else
                OutlinedButton(
                  onPressed: () => _annulerRapportDepose(etat),
                  child: const Text('Annuler dépôt'),
                ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: d == null ? null : () => _indiquerFinExercice(etat),
                child: const Text('Fin exercice'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: d == null ? null : () => _historiqueDepot(d),
                child: const Text('Historique'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _marquerRapportDepose(AppState etat) async {
    final date = TextEditingController(
      text: _maintenant.toIso8601String().substring(0, 10),
    );
    final ref = TextEditingController();
    final ok = await _dialogueFormulaire('Rapport déposé', [
      _champ(date, 'Date dépôt AAAA-MM-JJ', requis: true),
      _champ(ref, 'Référence'),
    ], valider: 'Rapport déposé');
    if (!ok || !mounted) return;
    try {
      await etat.api.updateDepotRapport(
        annee: _anneeRapportSel,
        statut: 'depose',
        dateDepot: date.text.trim(),
        reference: ref.text.trim().isEmpty ? null : ref.text.trim(),
      );
      _maj(() => _depotRapportVersion++);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rapport déposé, décompte arrêté')),
        );
      }
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _annulerRapportDepose(AppState etat) async {
    final ok = await _dialogueFormulaire('Annuler dépôt', [
      const Text('Décompte repris.'),
    ], valider: 'Annuler dépôt');
    if (!ok || !mounted) return;
    try {
      await etat.api.updateDepotRapport(
        annee: _anneeRapportSel,
        statut: 'a_preparer',
      );
      _maj(() => _depotRapportVersion++);
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _indiquerFinExercice(AppState etat) async {
    final fin = TextEditingController(text: '$_anneeRapportSel-12-31');
    final ok = await _dialogueFormulaire('Fin exercice', [
      _champ(fin, 'Fin exercice AAAA-MM-JJ', requis: true),
    ], valider: 'Enregistrer');
    if (!ok || !mounted) return;
    try {
      await etat.api.updateDepotRapport(
        annee: _anneeRapportSel,
        statut: 'a_preparer',
        finExercice: fin.text.trim(),
      );
      _maj(() => _depotRapportVersion++);
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _historiqueDepot(DepotRapport d) async {
    await showDialog<void>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text('Historique ${d.annee}, ${d.nomCourt}'),
            content: SizedBox(
              width: 480,
              child:
                  d.historique.isEmpty
                      ? const Text('Aucun historique.')
                      : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final h in d.historique)
                            ListTile(
                              dense: true,
                              title: Text('${h['statut']}'),
                              subtitle: Text(
                                '${h['date_depot'] ?? ''} ${h['modele_code'] ?? ''}',
                              ),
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

  Widget _pageRapports(AppState etat, double marge, double rail) {
    final iso = (etat.church?.paysRapportIso ?? '').trim().toUpperCase();
    final code = RapportVerrouilleMaquette.codeModelePourPays(
      iso,
      etat.church?.modeleFinancier,
    );
    final titreModele =
        code == 'sycebnl'
            ? '${RapportVerrouilleMaquette.nomPays(iso)}, SYCEBNL'
            : modeleFinancierParCode(code).titre;
    final annees = anneesDisponibles(
      _fin.ecritures,
      anneeCourante: _maintenant.year,
    );
    final resume = _resumeRapport;
    final totaux = totauxPeriode(
      filtrerEcritures(_fin.ecritures, annee: _anneeRapportSel),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(marge, 12, marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entetePage(
            etat,
            'Rapports dirigeants',
            periode: 'Mensuel · comparer · $_anneeRapportSel',
            actions: [
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: OutlinedButton.icon(
                  onPressed: () => _comparerRapport18(etat),
                  icon: const Icon(Icons.compare_arrows_rounded, size: 16),
                  label: const Text('Comparer'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: FilledButton.icon(
                  onPressed: () => _envoyerConseil18(etat, totaux),
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const Text('Envoyer conseil'),
                  style: FilledButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleu,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _panneauDepotRapport(etat),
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                          child: Row(
                            children: [
                              _drapeauReel(iso),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      titreModele,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      iso.isEmpty
                                          ? RapportVerrouilleMaquette.nomPays(
                                            iso,
                                          )
                                          : '${RapportVerrouilleMaquette.nomPays(iso)} · $iso',
                                      maxLines: 1,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: BureauCouleurs.attenue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: BureauCouleurs.fondDoux,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.lock_rounded,
                                      size: 14,
                                      color: BureauCouleurs.attenue,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Verrouillé',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: BureauCouleurs.attenue,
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
                          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  for (final a in annees)
                                    _chipChoix(
                                      '$a',
                                      _anneeRapportSel == a,
                                      () => _choisirAnneeRapport(etat, a),
                                    ),
                                  const Expanded(child: SizedBox()),
                                  _boutonExport(
                                    'PDF ${_libelleModeleRapport(etat)}',
                                    Icons.picture_as_pdf_rounded,
                                    resume == null
                                        ? null
                                        : () => _exporterSycebnlPdf(etat),
                                    raisonDesactive:
                                        resume == null
                                            ? 'Aucun état chargé pour cette année'
                                            : null,
                                  ),
                                  const SizedBox(width: 8),
                                  _boutonExport(
                                    'Excel',
                                    Icons.table_view_rounded,
                                    resume == null
                                        ? null
                                        : () => _exporterExcel(etat, resume),
                                    raisonDesactive:
                                        resume == null
                                            ? 'Aucun état chargé pour cette année'
                                            : null,
                                  ),
                                  const SizedBox(width: 8),
                                  _boutonExport(
                                    'CSV',
                                    Icons.download_rounded,
                                    () => _exporterCsvRapport(etat),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  _boutonExport(
                                    'PDF détail',
                                    Icons.list_alt_rounded,
                                    () => _exporterFinancesPdf(etat, true),
                                  ),
                                  const SizedBox(width: 8),
                                  _boutonExport(
                                    'PDF résumé',
                                    Icons.summarize_rounded,
                                    () => _exporterFinancesPdf(etat, false),
                                  ),
                                  const SizedBox(width: 8),
                                  _boutonExport(
                                    'Imprimer états',
                                    Icons.print_rounded,
                                    resume == null
                                        ? null
                                        : () => _imprimerEtats(etat, resume),
                                    raisonDesactive:
                                        resume == null
                                            ? 'Aucun état chargé pour cette année'
                                            : null,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (resume == null && !_sycebnlEnCours)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
                            child: Text(
                              'PDF, Excel et Imprimer désactivés, aucun état chargé pour cette année.',
                              style: TextStyle(
                                fontSize: 12,
                                color: BureauCouleurs.attenue,
                              ),
                            ),
                          ),
                        const Divider(height: 1, color: BureauCouleurs.bordure),
                        Expanded(
                          child:
                              _sycebnlEnCours
                                  ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                  : resume == null
                                  ? const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: Text(
                                      'Aucun état chargé pour cette année.',
                                      style: TextStyle(
                                        color: BureauCouleurs.attenue,
                                        fontSize: 13,
                                      ),
                                    ),
                                  )
                                  : _tableauDense(
                                    colonnes: const [
                                      ('État', 2),
                                      ('Poste', 5),
                                      ('Montant', 3),
                                    ],
                                    colonnesDroite: const {2},
                                    lignes: [
                                      for (final l in _lignesSycebnl(resume))
                                        [l.$1, l.$2, _montant(etat, l.$3)],
                                    ],
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(width: rail, child: _railFinances(etat, totaux)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _boutonExport(
    String libelle,
    IconData icone,
    VoidCallback? onTap, {
    String? raisonDesactive,
  }) {
    final bouton = SizedBox(
      width: 140,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icone, size: 16),
        label: Text(libelle, maxLines: 1),
        style: OutlinedButton.styleFrom(
          foregroundColor: BureauCouleurs.bleuFonce,
          side: const BorderSide(color: BureauCouleurs.bordure),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
      ),
    );
    if (onTap != null || raisonDesactive == null) return bouton;
    return Tooltip(message: raisonDesactive, child: bouton);
  }

  /// Drapeau réel du pays d'inscription, dessiné en bandes nettes.
  /// L'emoji régional se rend en barres cassées sans police emoji.
  Widget _drapeauReel(String iso) {
    const bandes = <String, (bool, List<Color>)>{
      'CI': (true, [Color(0xFFF77F00), Colors.white, Color(0xFF009E60)]),
      'SN': (true, [Color(0xFF00853F), Color(0xFFFDEF42), Color(0xFFE31B23)]),
      'ML': (true, [Color(0xFF14B53A), Color(0xFFFCD116), Color(0xFFCE1126)]),
      'BF': (false, [Color(0xFFEF2B2D), Color(0xFF009E49)]),
      'NE': (false, [Color(0xFFE05206), Colors.white, Color(0xFF0DB02B)]),
      'TG': (
        false,
        [
          Color(0xFF006A4E),
          Color(0xFFFFCE00),
          Color(0xFF006A4E),
          Color(0xFFFFCE00),
          Color(0xFF006A4E),
        ],
      ),
      'BJ': (true, [Color(0xFF008751), Color(0xFFFCD116), Color(0xFFE8112D)]),
      'GW': (false, [Color(0xFFCE1126), Color(0xFFFCD116), Color(0xFF009E49)]),
      'CM': (true, [Color(0xFF007A5E), Color(0xFFCE1126), Color(0xFFFCD116)]),
      'CG': (true, [Color(0xFF009543), Color(0xFFFBDE4A), Color(0xFFDC241F)]),
      'GA': (false, [Color(0xFF009E60), Color(0xFFFCD116), Color(0xFF3A75C4)]),
      'TD': (true, [Color(0xFF002654), Color(0xFFFECB00), Color(0xFFC60C30)]),
      'CF': (
        false,
        [Color(0xFF003082), Colors.white, Color(0xFF289728), Color(0xFFFFCE00)],
      ),
      'FR': (true, [Color(0xFF0055A4), Colors.white, Color(0xFFEF4135)]),
      'CA': (true, [Color(0xFFFF0000), Colors.white, Color(0xFFFF0000)]),
      'GH': (false, [Color(0xFFCE1126), Color(0xFFFCD116), Color(0xFF006B3F)]),
      'NG': (true, [Color(0xFF008751), Colors.white, Color(0xFF008751)]),
      'BE': (true, [Color(0xFF000000), Color(0xFFFDDA24), Color(0xFFEF3340)]),
      'CH': (false, [Color(0xFFFF0000), Colors.white, Color(0xFFFF0000)]),
      'DE': (false, [Color(0xFF000000), Color(0xFFDD0000), Color(0xFFFFCE00)]),
      'ES': (false, [Color(0xFFAA151B), Color(0xFFF1BF00), Color(0xFFAA151B)]),
      'IT': (true, [Color(0xFF009246), Colors.white, Color(0xFFCE2B37)]),
      'PT': (true, [Color(0xFF046A38), Color(0xFFDA291C)]),
      'NL': (false, [Color(0xFFAE1C28), Colors.white, Color(0xFF21468B)]),
      'IE': (true, [Color(0xFF169B62), Colors.white, Color(0xFFFF883E)]),
      'AT': (false, [Color(0xFFED2939), Colors.white, Color(0xFFED2939)]),
      'PL': (false, [Colors.white, Color(0xFFDC143C)]),
      'GB': (false, [Color(0xFF012169), Colors.white, Color(0xFFC8102E)]),
      'US': (false, [Color(0xFFB22234), Colors.white, Color(0xFF3C3B6E)]),
      'JP': (false, [Colors.white, Color(0xFFBC002D), Colors.white]),
      'BR': (false, [Color(0xFF009739), Color(0xFFFEDD00), Color(0xFF012169)]),
      'AU': (false, [Color(0xFF00008B), Colors.white, Color(0xFFFF0000)]),
      'AR': (false, [Color(0xFF74ACDF), Colors.white, Color(0xFF74ACDF)]),
      'CL': (false, [Color(0xFF0039A6), Colors.white, Color(0xFFD52B1E)]),
      'CO': (false, [Color(0xFFFCD116), Color(0xFF003893), Color(0xFFCE1126)]),
      'MX': (true, [Color(0xFF006847), Colors.white, Color(0xFFCE1126)]),
      'PE': (true, [Color(0xFFD91023), Colors.white, Color(0xFFD91023)]),
      'DO': (false, [Color(0xFF002D62), Colors.white, Color(0xFFCE1126)]),
      'HT': (false, [Color(0xFF00209F), Color(0xFFD21034)]),
      'DK': (false, [Color(0xFFC8102E), Colors.white, Color(0xFFC8102E)]),
      'FI': (false, [Colors.white, Color(0xFF002F6C), Colors.white]),
      'GR': (false, [Color(0xFF0D5EAF), Colors.white, Color(0xFF0D5EAF)]),
      'NO': (false, [Color(0xFFBA0C2F), Colors.white, Color(0xFF00205B)]),
      'SE': (false, [Color(0xFF006AA7), Color(0xFFFECC00), Color(0xFF006AA7)]),
      'RO': (true, [Color(0xFF002B7F), Color(0xFFFCD116), Color(0xFFCE1126)]),
      'ID': (false, [Color(0xFFFF0000), Colors.white]),
      'IN': (false, [Color(0xFFFF9933), Colors.white, Color(0xFF138808)]),
      'KR': (false, [Colors.white, Color(0xFFCD2E3A), Color(0xFF0047A0)]),
      'NZ': (false, [Color(0xFF00247D), Colors.white, Color(0xFFCC142B)]),
      'PH': (false, [Color(0xFF0038A8), Color(0xFFCE1126)]),
    };
    final def = bandes[iso];
    return Semantics(
      container: true,
      label: 'Drapeau $iso',
      child: Container(
        width: 46,
        height: 34,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: BureauCouleurs.fondDoux,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: BureauCouleurs.bordure),
        ),
        child:
            def == null
                ? Center(
                  child: Text(
                    iso.isEmpty ? '?' : iso,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                )
                : def.$1
                ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in def.$2)
                      Expanded(child: ColoredBox(color: c)),
                  ],
                )
                : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in def.$2)
                      Expanded(child: ColoredBox(color: c)),
                  ],
                ),
      ),
    );
  }

  Future<void> _exporterSycebnlPdf(AppState etat) async {
    if (_source3 == null) return;
    try {
      final octets = await _source3!.sycebnlPdf(
        etat,
        etatSycebnl: 'bilan',
        annee: _anneeRapportSel,
      );
      await _choisirImprimerOuEnregistrer(
        'rapport-bilan-$_anneeRapportSel.pdf',
        octets,
      );
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _exporterFinancesPdf(AppState etat, bool detail) async {
    if (_source3 == null) return;
    try {
      final octets = await _source3!.financesPdf(
        etat,
        detail: detail,
        annee: _anneeRapportSel,
      );
      await _choisirImprimerOuEnregistrer(
        'finances-${detail ? 'detail' : 'resume'}-$_anneeRapportSel.pdf',
        octets,
      );
    } catch (e) {
      await _erreur(e);
    }
  }

  Future<void> _exporterExcel(AppState etat, BureauResumeSycebnl r) async {
    final etats = EtatsSycebnl(
      annee: r.annee,
      produitsExploitation: r.produitsExploitation,
      chargesExploitation: r.chargesExploitation,
      produitsFinanciers: r.produitsFinanciers,
      chargesFinancieres: r.chargesFinancieres,
      actifImmobilise: r.actifImmobilise,
      actifCirculant: r.actifCirculant,
      tresorerieActif: r.tresorerieActif,
      fondsPropres: r.fondsPropres,
      dettes: r.dettes,
      tresoreriePassif: r.tresoreriePassif,
      notesRedigees: r.notesRedigees,
      montantsRattaches: r.montantsRattaches,
      fluxInvestissement: r.fluxInvestissement,
      fluxFinancement: r.fluxFinancement,
    );
    await _enregistrerFichier(
      'rapport-${r.annee}.xlsx',
      Uint8List.fromList(
        construireClasseurSycebnl(
          etats,
          nomModele: RapportVerrouilleMaquette.nomCourtModele(
            etat.church?.paysRapportIso,
            etat.church?.modeleFinancier,
          ),
        ),
      ),
      'xlsx',
    );
  }

  Future<void> _exporterCsvRapport(AppState etat) async {
    final ecritures = filtrerEcritures(
      _fin.ecritures.where((e) => e.origine != 'caisse').toList(),
      annee: _anneeRapportSel,
    );
    await _enregistrerFichier(
      'ecritures-$_anneeRapportSel.csv',
      Uint8List.fromList(utf8.encode(csvEcritures(ecritures))),
      'csv',
    );
  }

  Future<void> _imprimerEtats(AppState etat, BureauResumeSycebnl r) async {
    await _imprimerListe(
      etat,
      'États ${_libelleModeleRapport(etat)} ${r.annee}',
      const ['État', 'Poste', 'Montant'],
      [
        for (final l in _lignesSycebnl(r)) [l.$1, l.$2, _montant(etat, l.$3)],
      ],
    );
  }

  Future<void> _comparerRapport18(AppState etat) async {
    final annee = TextEditingController(text: '${_anneeRapportSel - 1}');
    final ok = await _dialogueFormulaire('Comparer rapports', [
      _champ(annee, 'Année à comparer', requis: true),
    ], valider: 'Comparer');
    if (!ok || !mounted) return;
    final autre = int.tryParse(annee.text) ?? _anneeRapportSel - 1;
    final a = totauxPeriode(
      filtrerEcritures(_fin.ecritures, annee: _anneeRapportSel),
    );
    final b = totauxPeriode(filtrerEcritures(_fin.ecritures, annee: autre));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            title: Text('Comparer $_anneeRapportSel et $autre'),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    dense: true,
                    title: const Text('Recettes'),
                    subtitle: Text(
                      '$_anneeRapportSel ${_montant(etat, a.recettes)} · '
                      '$autre ${_montant(etat, b.recettes)}',
                    ),
                  ),
                  ListTile(
                    dense: true,
                    title: const Text('Dépenses'),
                    subtitle: Text(
                      '$_anneeRapportSel ${_montant(etat, a.depenses)} · '
                      '$autre ${_montant(etat, b.depenses)}',
                    ),
                  ),
                  ListTile(
                    dense: true,
                    title: const Text('Solde'),
                    subtitle: Text(
                      '$_anneeRapportSel ${_montant(etat, a.solde)} · '
                      '$autre ${_montant(etat, b.solde)}',
                    ),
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

  Future<void> _envoyerConseil18(AppState etat, BureauTotaux totaux) async {
    await _action18(
      () => etat.api.createMessageInterne(
        sujet: 'Rapport dirigeants $_anneeRapportSel',
        corps:
            'Recettes ${_montant(etat, totaux.recettes)}, '
            'dépenses ${_montant(etat, totaux.depenses)}, '
            'solde ${_montant(etat, totaux.solde)}. '
            'Membres actifs ${_nombre(_donnees.membresActifs)}, '
            'présences du mois ${_nombre(_donnees.presencesMois)}.',
      ),
      'Rapport envoyé au conseil',
    );
  }

  Future<void> _nouveauLot3() async {
    _ouvrir(BureauModule.comptabilite);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted || _source3 == null) return;
    await _formulaireEcriture(context.read<AppState>());
  }

  /// Nouvel objectif, campagne réelle API, autosave.
  Future<void> _formulaireObjectif(AppState etat) async {
    final nom = TextEditingController();
    final objectif = TextEditingController();
    final fin = TextEditingController(text: '${_maintenant.year}-12-31');
    final autosave = BureauAutosave('objectif_nouveau', {
      'nom': nom,
      'objectif': objectif,
      'fin': fin,
    });
    await autosave.demarrer();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Nouvel objectif'),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (champ, libelle) in [
                    (nom, 'Nom *'),
                    (objectif, 'Objectif FCFA *'),
                    (fin, 'Date fin AAAA-MM-JJ'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                        controller: champ,
                        decoration: InputDecoration(
                          labelText: libelle,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ValueListenableBuilder<String>(
                    valueListenable: BureauAutosave.etat,
                    builder:
                        (context, valeur, _) => Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            valeur,
                            style: const TextStyle(fontSize: 12),
                          ),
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
                child: const Text('Créer'),
              ),
            ],
          ),
    );
    final montant =
        int.tryParse(objectif.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    if (ok != true || nom.text.trim().isEmpty || montant <= 0) return;
    try {
      await etat.api.createCampagne(
        nom: nom.text.trim(),
        objectifFcfa: montant,
        dateDebut: _maintenant.toIso8601String().substring(0, 10),
        dateFin: fin.text.trim(),
        statut: 'active',
        visibleMembres: true,
      );
      await autosave.effacer();
      await _charger();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Objectif créé')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Échec, brouillon gardé. $e')));
      }
    }
  }

  /// Nouvelle écriture, total présenté puis confirmation.
  /// Membre par matricule tapé ou scanné au clavier, ou recherche.
  Future<void> _formulaireEcriture(
    AppState etat, {
    String typeInitial = 'offrande',
  }) async {
    if (_source3 == null) return;
    if (!etat.canManageFinances) {
      await _erreur(const ApiException('Gestion des finances réservée.'));
      return;
    }
    var type = typeInitial;
    var canal = 'especes';
    var confirmation = false;
    String? membreId;
    var membreNom = '';
    final montant = TextEditingController();
    final libelle = TextEditingController();
    final reference = TextEditingController();
    final membreRecherche = TextEditingController();
    String deux(int v) => v.toString().padLeft(2, '0');
    final date = TextEditingController(
      text:
          '${_maintenant.year}-${deux(_maintenant.month)}-${deux(_maintenant.day)}',
    );
    final typeChoisi = TextEditingController(text: type);
    final canalChoisi = TextEditingController(text: canal);
    final autosave = BureauAutosave('ecriture_$typeInitial', {
      'montant': montant,
      'libelle': libelle,
      'reference': reference,
      'date': date,
      'type': typeChoisi,
      'canal': canalChoisi,
    });
    await autosave.demarrer();
    type = typeChoisi.text.isEmpty ? type : typeChoisi.text;
    canal = canalChoisi.text.isEmpty ? canal : canalChoisi.text;
    if (!mounted) return;
    const types = <String, String>{
      'dime': 'Dîme',
      'offrande': 'Offrande',
      'don': 'Don',
      'cotisation': 'Cotisation',
      'appel_fonds': 'Appel de fonds',
      'engagement': 'Engagement',
      'don_nature': 'Don en nature',
      'depense': 'Dépense',
      'entree': 'Entrée caisse',
      'sortie': 'Sortie caisse',
    };
    const canaux = bureauTypesPaiement;
    int montantLu() =>
        int.tryParse(montant.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    bool valide() {
      if (montantLu() <= 0) return false;
      if (const {'depense', 'entree', 'sortie'}.contains(type) &&
          libelle.text.trim().isEmpty) {
        return false;
      }
      if (type == 'cotisation' && membreId == null) return false;
      return true;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder:
          (contexte) => StatefulBuilder(
            builder:
                (contexte, majDialogue) => AlertDialog(
                  title: Text(
                    confirmation ? 'Confirmer l’écriture' : 'Nouvelle écriture',
                  ),
                  content: SizedBox(
                    width: 560,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!confirmation) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: type,
                                    decoration: const InputDecoration(
                                      labelText: 'Type *',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    items: [
                                      for (final e in types.entries)
                                        DropdownMenuItem(
                                          value: e.key,
                                          child: Text(e.value),
                                        ),
                                    ],
                                    onChanged:
                                        (v) => majDialogue(() {
                                          type = v ?? type;
                                          typeChoisi.text = type;
                                        }),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: canal,
                                    decoration: const InputDecoration(
                                      labelText: 'Canal *',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    items: [
                                      for (final e in canaux.entries)
                                        DropdownMenuItem(
                                          value: e.key,
                                          child: Text(e.value),
                                        ),
                                    ],
                                    onChanged:
                                        (v) => majDialogue(() {
                                          canal = v ?? canal;
                                          canalChoisi.text = canal;
                                        }),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: montant,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) => majDialogue(() {}),
                                    decoration: InputDecoration(
                                      labelText: 'Montant (${etat.devise}) *',
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _champ(date, 'Date AAAA-MM-JJ'),
                                ),
                              ],
                            ),
                            _champ(
                              libelle,
                              const {
                                    'depense',
                                    'entree',
                                    'sortie',
                                  }.contains(type)
                                  ? 'Motif'
                                  : 'Note',
                              requis: const {
                                'depense',
                                'entree',
                                'sortie',
                              }.contains(type),
                            ),
                            if (!const {'entree', 'sortie'}.contains(type))
                              _champ(
                                reference,
                                type == 'depense'
                                    ? 'Référence facture externe'
                                    : 'Référence transaction externe',
                              ),
                            const ListTile(
                              dense: true,
                              leading: Icon(Icons.lock_outline_rounded),
                              title: Text('Référence automatique'),
                              subtitle: Text(
                                'Numéro séquentiel généré, non modifiable',
                              ),
                            ),
                            if (!const {
                              'depense',
                              'entree',
                              'sortie',
                            }.contains(type)) ...[
                              TextField(
                                controller: membreRecherche,
                                onChanged: (_) {
                                  final q = normaliserRecherche(
                                    membreRecherche.text,
                                  );
                                  final exact =
                                      _donnees.membresLot2
                                          .where(
                                            (m) =>
                                                normaliserRecherche(
                                                  m.matricule,
                                                ) ==
                                                q,
                                          )
                                          .firstOrNull;
                                  majDialogue(() {
                                    membreId = exact?.id;
                                    membreNom = exact?.nom ?? '';
                                  });
                                },
                                decoration: const InputDecoration(
                                  labelText: 'Matricule ou recherche membre',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                              if (membreNom.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    membreNom,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: BureauCouleurs.vert,
                                    ),
                                  ),
                                ),
                              ..._donnees.membresLot2
                                  .where((m) {
                                    final q = normaliserRecherche(
                                      membreRecherche.text,
                                    );
                                    return q.isNotEmpty &&
                                        normaliserRecherche(
                                          '${m.nom} ${m.matricule}',
                                        ).contains(q);
                                  })
                                  .take(5)
                                  .map(
                                    (m) => ListTile(
                                      dense: true,
                                      title: Text(m.nom),
                                      subtitle: Text(m.matricule),
                                      onTap:
                                          () => majDialogue(() {
                                            membreId = m.id;
                                            membreNom = m.nom;
                                            membreRecherche.text = m.matricule;
                                          }),
                                    ),
                                  ),
                              const SizedBox(height: 12),
                            ],
                          ] else ...[
                            Text(
                              '${types[type]} · ${canaux[canal]}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (libelle.text.trim().isNotEmpty)
                              Text(libelle.text.trim()),
                            if (reference.text.trim().isNotEmpty)
                              Text(
                                'Référence externe ${reference.text.trim()}',
                              ),
                            const Text(
                              'Référence automatique à l’enregistrement',
                            ),
                            if (membreNom.isNotEmpty) Text(membreNom),
                            Text('Date ${date.text.trim()}'),
                            const SizedBox(height: 12),
                          ],
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: BureauCouleurs.bleuDoux,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Total : ${_montant(etat, montantLu())}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: BureauCouleurs.texte,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed:
                          () =>
                              confirmation
                                  ? majDialogue(() => confirmation = false)
                                  : Navigator.pop(contexte, false),
                      child: Text(confirmation ? 'Retour' : 'Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          !valide()
                              ? null
                              : () {
                                if (!confirmation) {
                                  majDialogue(() => confirmation = true);
                                } else {
                                  Navigator.pop(contexte, true);
                                }
                              },
                      child: Text(
                        confirmation ? 'Confirmer et enregistrer' : 'Vérifier',
                      ),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    final valeur = montantLu();
    final ref = reference.text.trim().isEmpty ? null : reference.text.trim();
    final jour = date.text.trim().isEmpty ? null : date.text.trim();
    try {
      final BureauEcriture r;
      if (type == 'depense') {
        r = await _source3!.creerDepense(
          etat,
          montant: valeur,
          motif: libelle.text.trim(),
          canal: canal == 'mtn_momo' ? 'mtn_money' : canal,
          reference: ref,
          date: jour,
        );
      } else if (type == 'entree' || type == 'sortie') {
        r = await _source3!.mouvementCaisse(
          etat,
          type: type,
          montant: valeur,
          motif: libelle.text.trim(),
          canal: canal,
        );
      } else {
        r = await _source3!.creerRecette(
          etat,
          type: type,
          montant: valeur,
          canal: canal,
          membreId: membreId,
          reference: ref,
          note: libelle.text.trim().isEmpty ? null : libelle.text.trim(),
          date: jour,
        );
      }
      await autosave.effacer();
      await _apresEcriture(r, 'Écriture enregistrée');
    } catch (e) {
      await _erreur(e);
    }
  }
}
