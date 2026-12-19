part of 'bureau_app.dart';

/// QR intelligent de présence, logiciel, maquette validée.
/// Session par culte, QR signé renouvelé 30 secondes, arrivées
/// en direct, doublons refusés, borne USB HID, recherche accueil
/// sans téléphone, projection plein écran, réglages zone.
/// Écodim séparé, enfants jamais pointés par QR public.
class _BureauQrPresencePage extends StatefulWidget {
  const _BureauQrPresencePage();

  @override
  State<_BureauQrPresencePage> createState() => _BureauQrPresencePageState();
}

class _BureauQrPresencePageState extends State<_BureauQrPresencePage> {
  List<Culte> _cultes = const [];
  String? _culteId;
  VueQrPresence _vue = const VueQrPresence();
  bool _chargement = true;
  bool _enCours = false;
  String? _message;
  bool _messageOk = true;
  int _secondes = 30;
  Timer? _minuterie;
  Timer? _rafraichissement;
  final _borne = TextEditingController();
  final _borneFocus = FocusNode();
  final _recherche = TextEditingController();
  List<MembreRechercheQr> _resultats = const [];

  ApiService get _api => context.read<AppState>().api;
  SessionQrPresence? get _session => _vue.session;

  @override
  void initState() {
    super.initState();
    _chargerCultes();
    _minuterie = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _session?.ouverte != true) return;
      setState(() => _secondes = _secondes > 1 ? _secondes - 1 : 30);
    });
    _rafraichissement = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && _session != null && !_enCours) _rafraichir();
    });
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    _rafraichissement?.cancel();
    _borne.dispose();
    _borneFocus.dispose();
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _chargerCultes() async {
    try {
      final cultes = await _api.getCultes();
      cultes.sort((a, b) => a.dateHeure.compareTo(b.dateHeure));
      if (!mounted) return;
      final maintenant = DateTime.now();
      Culte? defaut;
      for (final culte in cultes) {
        final date = DateTime.tryParse(culte.dateHeure);
        if (date != null &&
            date.year == maintenant.year &&
            date.month == maintenant.month &&
            date.day == maintenant.day) {
          defaut = culte;
          break;
        }
      }
      defaut ??=
          cultes
              .where(
                (c) =>
                    DateTime.tryParse(
                      c.dateHeure,
                    )?.isAfter(maintenant.subtract(const Duration(hours: 6))) ??
                    false,
              )
              .firstOrNull;
      defaut ??= cultes.lastOrNull;
      setState(() {
        _cultes = cultes;
        _culteId = defaut?.id;
        _chargement = false;
      });
      if (_culteId != null) await _reprendreSession();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _message = e is ApiException ? e.message : 'Chargement refusé.';
        _messageOk = false;
      });
    }
  }

  void _appliquer(VueQrPresence vue) {
    if (!mounted) return;
    setState(() {
      _vue = vue;
      _secondes = vue.session?.renouvelleDansSecondes ?? 30;
    });
  }

  Future<void> _reprendreSession() async {
    final culteId = _culteId;
    if (culteId == null) return;
    try {
      _appliquer(await _api.sessionQrPresenceActive(culteId));
    } catch (_) {
      // Session absente ou API ancienne, ouverture proposée.
    }
  }

  Future<void> _rafraichir() async {
    final session = _session;
    if (session == null) return;
    try {
      _appliquer(await _api.sessionQrPresence(session.id));
    } catch (_) {
      // Réseau momentané, prochain passage dans cinq secondes.
    }
  }

  Future<void> _action(Future<VueQrPresence> Function() appel) async {
    if (_enCours) return;
    setState(() => _enCours = true);
    try {
      _appliquer(await appel());
    } catch (e) {
      _dire(e is ApiException ? e.message : 'Action refusée.', ok: false);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  void _dire(String texte, {bool ok = true}) {
    if (!mounted) return;
    setState(() {
      _message = texte;
      _messageOk = ok;
    });
  }

  Future<void> _ouvrirSession() async {
    final culteId = _culteId;
    if (culteId == null) return;
    await _action(() => _api.ouvrirSessionQrPresence(culteId));
    if (_session != null) {
      _dire('Session ouverte, QR renouvelé toutes les 30 secondes.');
      _borneFocus.requestFocus();
    }
  }

  Future<void> _pointerBorne() async {
    final session = _session;
    final code = _borne.text.trim();
    if (session == null || code.isEmpty) return;
    _borne.clear();
    try {
      final reponse = await _api.pointerBorneQrPresence(session.id, code);
      _dire('Présence pointée, ${reponse['membre_nom'] ?? ''}.');
    } catch (e) {
      _dire(e is ApiException ? e.message : 'Carte refusée.', ok: false);
    }
    await _rafraichir();
    if (mounted) _borneFocus.requestFocus();
  }

  Future<void> _chercher(String requete) async {
    final session = _session;
    if (session == null || requete.trim().length < 2) {
      setState(() => _resultats = const []);
      return;
    }
    try {
      final resultats = await _api.rechercherMembresQrPresence(
        session.id,
        requete.trim(),
      );
      if (mounted) setState(() => _resultats = resultats);
    } catch (e) {
      _dire(e is ApiException ? e.message : 'Recherche refusée.', ok: false);
    }
  }

  Future<void> _pointerRecherche(MembreRechercheQr membre) async {
    final session = _session;
    if (session == null) return;
    try {
      await _api.pointerRechercheQrPresence(session.id, membre.id);
      _dire('Présence pointée, ${membre.nom}.');
    } catch (e) {
      _dire(e is ApiException ? e.message : 'Pointage refusé.', ok: false);
    }
    await _rafraichir();
    await _chercher(_recherche.text);
  }

  String _heure(String? iso) {
    final date = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (date == null) return '';
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${deux(date.hour)} h ${deux(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      backgroundColor: BureauCouleurs.fond,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: BureauCouleurs.texte,
        title: const Text(
          'QR intelligent, présence',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (session != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Chip(
                label: Text(
                  session.ouverte
                      ? 'Session ouverte'
                      : session.pause
                      ? 'Session en pause'
                      : 'Session fermée',
                ),
                backgroundColor: BureauCouleurs.bleuDoux,
                side: BorderSide.none,
              ),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body:
          _chargement
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                builder: (context, contraintes) {
                  final large = contraintes.maxWidth >= 1050;
                  final principal = _principal(session);
                  final rail = _rail(session);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child:
                        large
                            ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: principal),
                                const SizedBox(width: 16),
                                SizedBox(width: 320, child: rail),
                              ],
                            )
                            : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                principal,
                                const SizedBox(height: 16),
                                rail,
                              ],
                            ),
                  );
                },
              ),
    );
  }

  Widget _principal(SessionQrPresence? session) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _culteId,
                decoration: const InputDecoration(
                  labelText: 'Culte',
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white,
                ),
                items: [
                  for (final culte in _cultes)
                    DropdownMenuItem(
                      value: culte.id,
                      child: Text(
                        '${culte.titre} · ${culte.dateHeure.replaceFirst('T', ' ')}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) async {
                  setState(() {
                    _culteId = id;
                    _vue = const VueQrPresence();
                    _resultats = const [];
                  });
                  await _reprendreSession();
                },
              ),
            ),
            const SizedBox(width: 12),
            if (session == null)
              FilledButton.icon(
                onPressed: _culteId == null || _enCours ? null : _ouvrirSession,
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Ouvrir la session'),
                style: FilledButton.styleFrom(
                  backgroundColor: BureauCouleurs.bleu,
                  minimumSize: const Size(0, 52),
                ),
              ),
          ],
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color:
                  _messageOk
                      ? BureauCouleurs.bleuDoux
                      : const Color(0xFFFDECEA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _message!,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color:
                    _messageOk
                        ? BureauCouleurs.bleuFonce
                        : BureauCouleurs.rouge,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _chiffre('${_vue.presents}', 'Présents'),
            _chiffre('${_vue.membres}', 'Membres'),
            _chiffre('${_vue.visiteurs}', 'Visiteurs'),
            _chiffre('${_vue.doublonsRefuses}', 'Doublons refusés'),
          ],
        ),
        const SizedBox(height: 16),
        _panneauQr(
          'Arrivées récentes',
          enfant:
              _vue.arrivees.isEmpty
                  ? const Text(
                    'Aucune arrivée pointée pour ce culte.',
                    style: TextStyle(color: BureauCouleurs.attenue),
                  )
                  : Column(
                    children: [
                      for (final arrivee in _vue.arrivees)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: BureauCouleurs.bleuDoux,
                            child: Text(
                              arrivee.nom.isEmpty
                                  ? '?'
                                  : arrivee.nom.characters.first.toUpperCase(),
                              style: const TextStyle(
                                color: BureauCouleurs.bleu,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            arrivee.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            arrivee.type == 'visiteur'
                                ? 'Visiteur, accueil à saluer'
                                : 'Membre',
                          ),
                          trailing: Text(
                            '${_heure(arrivee.heure)} · ${libelleSourceQr(arrivee.source)}',
                            style: const TextStyle(
                              color: BureauCouleurs.attenue,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
        ),
        const SizedBox(height: 16),
        _panneauQr(
          'Sans téléphone',
          enfant: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _borne,
                focusNode: _borneFocus,
                enabled: session?.ouverte ?? false,
                onSubmitted: (_) => _pointerBorne(),
                decoration: const InputDecoration(
                  labelText: 'Borne USB, scannez la carte de membre',
                  hintText: 'Lecteur clavier, Entrée automatique',
                  prefixIcon: Icon(Icons.qr_code_scanner_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _recherche,
                enabled: session?.ouverte ?? false,
                onChanged: _chercher,
                decoration: const InputDecoration(
                  labelText: 'Recherche accueil, nom, téléphone ou matricule',
                  prefixIcon: Icon(Icons.search_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              for (final membre in _resultats)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    membre.nom,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(membre.matricule),
                  trailing:
                      membre.dejaPointe
                          ? const Chip(
                            label: Text('Déjà pointé'),
                            side: BorderSide.none,
                          )
                          : FilledButton(
                            onPressed: () => _pointerRecherche(membre),
                            style: FilledButton.styleFrom(
                              backgroundColor: BureauCouleurs.bleu,
                            ),
                            child: const Text('Pointer'),
                          ),
                ),
              const Divider(height: 28),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.child_care_rounded,
                  color: BureauCouleurs.bleu,
                ),
                title: Text(
                  'Écodim séparé',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  'Enfants pointés par responsable, jamais par QR public.',
                ),
                trailing: Chip(label: Text('Protégé'), side: BorderSide.none),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chiffre(String valeur, String libelle) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BureauCouleurs.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valeur,
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
          ),
          Text(libelle, style: const TextStyle(color: BureauCouleurs.attenue)),
        ],
      ),
    );
  }

  Widget _panneauQr(String titre, {required Widget enfant}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BureauCouleurs.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titre,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          enfant,
        ],
      ),
    );
  }

  Widget _rail(SessionQrPresence? session) {
    if (session == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panneauQr(
            'QR de session',
            enfant: const Text(
              'Choisissez le culte, puis ouvrez la session. Le QR signé se renouvelle toutes les 30 secondes.',
              style: TextStyle(color: BureauCouleurs.attenue, height: 1.45),
            ),
          ),
          const SizedBox(height: 16),
          _panneauQr(
            'Zone et balise',
            enfant: const FormulaireReglagesPresence(compact: true),
          ),
        ],
      );
    }
    return _panneauQr(
      'QR de session',
      enfant: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: BureauCouleurs.fondDoux,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                if (session.qrContenu != null)
                  QrImageView(
                    data: session.qrContenu!,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                  )
                else
                  const SizedBox(
                    height: 220,
                    child: Center(
                      child: Text(
                        'QR en pause',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: BureauCouleurs.attenue,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  session.ouverte
                      ? 'Renouvelé dans $_secondes s'
                      : 'Session ${session.pause ? 'en pause' : 'fermée'}',
                  style: const TextStyle(
                    color: BureauCouleurs.bleu,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _enCours || !session.ouverte
                          ? null
                          : () => _action(
                            () => _api.renouvelerSessionQrPresence(session.id),
                          ),
                  child: const Text('Renouveler'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _enCours
                          ? null
                          : () => _action(
                            () => _api.reglerSessionQrPresence(
                              session.id,
                              statut: session.pause ? 'ouverte' : 'pause',
                            ),
                          ),
                  child: Text(session.pause ? 'Reprendre' : 'Pause'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: session.ouverte ? _projection : null,
            icon: const Icon(Icons.cast_rounded),
            label: const Text('Projection'),
            style: FilledButton.styleFrom(
              backgroundColor: BureauCouleurs.bleu,
              minimumSize: const Size(0, 50),
            ),
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Invitation zone église',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('Après toucher membre, position locale.'),
            value: session.invitationZone,
            onChanged:
                (v) => _action(
                  () => _api.reglerSessionQrPresence(
                    session.id,
                    invitationZone: v,
                  ),
                ),
          ),
          Text(
            'Rayon, ${session.rayonMetres} m',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const Text(
            'Invitation seulement, jamais preuve unique.',
            style: TextStyle(color: BureauCouleurs.attenue),
          ),
          Slider(
            value: session.rayonMetres.toDouble(),
            min: 50,
            max: 500,
            divisions: 18,
            label: '${session.rayonMetres} m',
            onChanged: (_) {},
            onChangeEnd:
                (v) => _action(
                  () => _api.reglerSessionQrPresence(
                    session.id,
                    rayonMetres: v.round(),
                  ),
                ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Balise entrée',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('Invitation entrée, jamais preuve.'),
            value: session.baliseEntree,
            onChanged:
                (v) => _action(
                  () =>
                      _api.reglerSessionQrPresence(session.id, baliseEntree: v),
                ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Visiteurs par QR',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('Formulaire et consentement requis.'),
            value: session.visiteursQr,
            onChanged:
                (v) => _action(
                  () =>
                      _api.reglerSessionQrPresence(session.id, visiteursQr: v),
                ),
          ),
          const Divider(height: 28),
          const Text('Fenêtre', style: TextStyle(fontWeight: FontWeight.w800)),
          const Text(
            'Ouverture 45 minutes avant. Fermeture 30 minutes après.',
            style: TextStyle(color: BureauCouleurs.attenue),
          ),
          const Divider(height: 32),
          const FormulaireReglagesPresence(compact: true),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed:
                _enCours
                    ? null
                    : () => _action(
                      () => _api.reglerSessionQrPresence(
                        session.id,
                        statut: 'fermee',
                      ),
                    ),
            child: const Text('Fermer la session'),
          ),
        ],
      ),
    );
  }

  Future<void> _projection() async {
    final session = _session;
    if (session == null) return;
    await showDialog<void>(
      context: context,
      builder:
          (_) => _ProjectionQrPresence(
            api: _api,
            sessionId: session.id,
            vueInitiale: _vue,
          ),
    );
    await _rafraichir();
  }
}

/// Projection, grand QR renouvelé, trois étapes, compteur présents.
class _ProjectionQrPresence extends StatefulWidget {
  const _ProjectionQrPresence({
    required this.api,
    required this.sessionId,
    required this.vueInitiale,
  });

  final ApiService api;
  final String sessionId;
  final VueQrPresence vueInitiale;

  @override
  State<_ProjectionQrPresence> createState() => _ProjectionQrPresenceState();
}

class _ProjectionQrPresenceState extends State<_ProjectionQrPresence> {
  late VueQrPresence _vue = widget.vueInitiale;
  Timer? _rafraichissement;

  @override
  void initState() {
    super.initState();
    _rafraichissement = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        final vue = await widget.api.sessionQrPresence(widget.sessionId);
        if (mounted) setState(() => _vue = vue);
      } catch (_) {
        // Projection gardée, prochain passage dans cinq secondes.
      }
    });
  }

  @override
  void dispose() {
    _rafraichissement?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _vue.session;
    return Dialog.fullscreen(
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0B3D91), Color(0xFF1877F2), Color(0xFF69A7FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(36),
              child: LayoutBuilder(
                builder: (context, contraintes) {
                  final large = contraintes.maxWidth >= 900;
                  final qr = Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (session?.qrContenu != null)
                          QrImageView(
                            data: session!.qrContenu!,
                            version: QrVersions.auto,
                            size: large ? 340 : 260,
                            backgroundColor: Colors.white,
                          ),
                        const SizedBox(height: 12),
                        Text(
                          'Nouveau code dans '
                          '${session?.renouvelleDansSecondes ?? 30} s',
                          style: const TextStyle(
                            color: Color(0xFF1877F2),
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  );
                  final texte = Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${session?.egliseNom ?? ''}, ${session?.culteTitre ?? ''}',
                        style: const TextStyle(
                          color: Color(0xFFDBEAFE),
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Bienvenue, pointez votre présence',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 52,
                          height: 1.05,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Un scan suffit. Membre reconnu automatiquement, nouveau accueilli en douceur.',
                        style: TextStyle(
                          color: Color(0xFFEAF2FE),
                          fontSize: 21,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 22),
                      for (final (numero, etape) in [
                        ('1', 'Ouvrez l’appareil photo ou e-System'),
                        ('2', 'Scannez le QR à l’écran'),
                        ('3', 'Confirmez, présence pointée'),
                      ]) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0x33FFFFFF),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0x55FFFFFF)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.white,
                                child: Text(
                                  numero,
                                  style: const TextStyle(
                                    color: Color(0xFF1877F2),
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  etape,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        '${_vue.presents} présents, merci',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  );
                  return large
                      ? Row(
                        children: [
                          qr,
                          const SizedBox(width: 40),
                          Expanded(child: texte),
                        ],
                      )
                      : SingleChildScrollView(
                        child: Column(
                          children: [qr, const SizedBox(height: 28), texte],
                        ),
                      );
                },
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton(
                tooltip: 'Fermer la projection',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
