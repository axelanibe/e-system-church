part of 'bureau_app.dart';

/// Certificats bureau, copie maquette validée
/// maquette-certificats-templates. Porte unique Documents
/// et actes, onglet Certificats. Galerie douze templates
/// premium bleu blanc, éditeur A4 paysage, génération
/// compte membre, lot promotion, ajout manuel, registre
/// numéro QR statuts archive révocation. Modèles et
/// registre par API, aucun nom fictif, états vides nets.

/// Templates premium, couleurs et motifs au choix église.
const templatesCertificatsBureau = <(String, String, String, String)>[
  (
    'royal',
    'Royal Classique',
    'Double cadre, coins ornés, sceau central.',
    'Classique',
  ),
  (
    'vague',
    'Vague Moderne',
    'Vague bleue en bas, lecture claire et douce.',
    'Moderne',
  ),
  (
    'minimal',
    'Minimal Pur',
    'Beaucoup d’air, une ligne fine, essentiel seul.',
    'Minimal',
  ),
  (
    'arche',
    'Arche Cathédrale',
    'Grande arche centrale, esprit solennel.',
    'Élégant',
  ),
  (
    'geometrique',
    'Géométrique',
    'Angles bleus nets, rendu contemporain.',
    'Moderne',
  ),
  (
    'sceau_central',
    'Sceau Central',
    'Grand sceau en filigrane derrière le texte.',
    'Classique',
  ),
  (
    'lignes',
    'Lignes Fines',
    'Filets fins, typographie raffinée et calme.',
    'Élégant',
  ),
  (
    'cercles',
    'Cercles',
    'Cercles concentriques, douceur graphique.',
    'Moderne',
  ),
  (
    'bande',
    'Bande Latérale',
    'Bande bleue verticale, nom de l’église debout.',
    'Moderne',
  ),
  (
    'cadre_epais',
    'Cadre Épais',
    'Cadre bleu profond, présence forte au mur.',
    'Classique',
  ),
  (
    'laurier',
    'Laurier',
    'Branches de laurier, honneur et réussite.',
    'Élégant',
  ),
  ('horizon', 'Horizon', 'Bandeau bleu en tête, logo en médaillon.', 'Moderne'),
];

/// Usages, modèle par défaut chacun, titre et texte de départ.
const usagesCertificatsBureau = <(String, String, String, String, String)>[
  (
    'bapteme',
    'Baptême',
    'royal',
    'Certificat de baptême',
    'a reçu le baptême par immersion le {{date}} à {{lieu}}, '
        'au sein de {{église}}. Nous rendons grâce à Dieu pour '
        'ce pas de foi et cette vie nouvelle en Jésus-Christ.',
  ),
  (
    'anniversaire',
    'Anniversaire',
    'cercles',
    'Certificat d’anniversaire',
    'est célébré ce {{date}} à {{lieu}}, au sein de {{église}}. '
        'Nous rendons grâce à Dieu pour une année de plus, '
        'sa fidélité et sa grâce sur sa vie.',
  ),
  (
    'mariage',
    'Mariage',
    'arche',
    'Certificat de mariage',
    'ont uni leurs vies devant Dieu le {{date}} à {{lieu}}, '
        'au sein de {{église}}. Que le Seigneur bénisse cette '
        'alliance et garde ce foyer dans sa paix.',
  ),
  (
    'diplome',
    'Diplôme',
    'laurier',
    'Diplôme',
    'a suivi avec succès la formation {{promotion}} et reçoit '
        'ce diplôme le {{date}} à {{lieu}}, au sein de {{église}}.',
  ),
  (
    'promotion',
    'Promotion',
    'vague',
    'Certificat de promotion',
    'a terminé la promotion {{promotion}} et reçoit ce '
        'certificat le {{date}} à {{lieu}}, au sein de {{église}}.',
  ),
];

/// Payload QR de vérification, URL registre ou numéro seul.
String payloadVerificationCertificat(String baseUrl, String numero) {
  final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty || numero.trim().isEmpty) return numero.trim();
  return '$base/certificats/verification/${Uri.encodeComponent(numero.trim())}';
}

class _BeneficiaireCertificat {
  const _BeneficiaireCertificat({
    required this.nom,
    this.memberId,
    this.matricule = '',
    this.source = 'manuel',
    this.promotion = '',
    this.complement = '',
    this.dateEvenement = '',
  });
  final String nom;
  final String? memberId;
  final String matricule;
  final String source;
  final String promotion;
  final String complement;
  final String dateEvenement;

  Map<String, dynamic> toJson() => {
    'nom': nom,
    if (memberId != null) 'member_id': memberId,
    if (matricule.isNotEmpty) 'matricule': matricule,
    'source': source,
    if (promotion.isNotEmpty) 'promotion': promotion,
    if (complement.isNotEmpty) 'complement': complement,
    if (dateEvenement.isNotEmpty) 'date_evenement': dateEvenement,
  };
}

/// Page certificats, quatre étapes maquette.
class BureauCertificatsPage extends StatefulWidget {
  const BureauCertificatsPage({
    super.key,
    required this.etat,
    required this.marge,
    required this.membresExistants,
    required this.dateReference,
  });
  final AppState etat;
  final double marge;

  /// Comptes membres déjà chargés par le bureau, priorité.
  /// Vide, repli API getMembers.
  final List<BureauMembre> membresExistants;
  final DateTime dateReference;

  @override
  State<BureauCertificatsPage> createState() => _BureauCertificatsPageState();
}

class _BureauCertificatsPageState extends State<BureauCertificatsPage> {
  int _etape = 0;
  String _usage = 'bapteme';
  String _template = 'royal';
  String _categorie = 'Tous';
  String _rechercheTemplate = '';
  bool _chargement = true;
  String? _erreurApi;
  List<Map<String, dynamic>> _modeles = const [];
  List<Map<String, dynamic>> _registre = const [];
  List<BureauMembre> _membres = const [];
  final Map<String, String> _defautsUsage = {
    for (final u in usagesCertificatsBureau) u.$1: u.$3,
  };
  String? _modeleId;
  String _modeleNom = '';

  final _eglise = TextEditingController();
  final _titre = TextEditingController();
  final _intro = TextEditingController(text: 'Ce certificat atteste que');
  final _nomApercu = TextEditingController(text: 'Nom du bénéficiaire');
  final _texte = TextEditingController();
  final _date = TextEditingController();
  final _lieu = TextEditingController();
  final _sign1 = TextEditingController();
  final _fonction1 = TextEditingController(text: 'Pasteur principal');
  final _sign2 = TextEditingController();
  final _fonction2 = TextEditingController(text: 'Responsable du département');
  final _rechercheMembre = TextEditingController();
  final _manuelPrenom = TextEditingController();
  final _manuelNom = TextEditingController();
  final _manuelComplement = TextEditingController();
  final _manuelDate = TextEditingController();
  final _rechercheRegistre = TextEditingController();
  final _verification = TextEditingController();

  int _couleur = 0xFF1463D8;
  int _couleurFond = 0xFFFFFFFF;
  int _couleurCadre = 0xFF1463D8;
  int _couleurTexte = 0xFF0D1C2E;
  int _couleurAccent = 0xFF1463D8;
  double _logoEchelle = 1;
  double _logoPositionX = 0;
  double _logoPositionY = 0;
  double _logoMarge = 6;
  bool _logoFondBlanc = false;
  String _motif = 'aucun';
  Uint8List? _motifBytes;
  String _motifNom = '';
  double _motifTaille = 1;
  double _motifOpacite = 0.16;
  double _motifPositionX = 0;
  double _motifPositionY = 0;
  bool _motifRepetition = false;
  Uint8List? _logoBytes;
  String _logoNom = '';
  String _logoStyle = 'colombe';
  bool _alignGauche = false;
  double _echelleTitre = 1;
  double _echelleNom = 1;
  bool _sceau = true;
  bool _qr = true;
  bool _logoVisible = true;
  bool _deuxieme = true;
  String _styleSignature = 'cursive';

  int _sourceGeneration = 0;
  final Set<String> _membresCoches = {};
  String? _promotionChoisie;
  final Set<String> _promotionCoches = {};
  final List<_BeneficiaireCertificat> _beneficiaires = [];
  String _filtreRegistreUsage = '';
  bool _generationEnCours = false;
  String? _cleIdempotenceGeneration;

  static const _palettes = <(String, int, int, int, int)>[
    ('Bleu blanc', 0xFFFFFFFF, 0xFF1463D8, 0xFF0D1C2E, 0xFF1463D8),
    ('Bordeaux crème', 0xFFFFF8EE, 0xFF7A1F2B, 0xFF35151B, 0xFFB7791F),
    ('Forêt blanc', 0xFFFFFFFF, 0xFF176B4D, 0xFF10251D, 0xFF2E9E6B),
    ('Terracotta', 0xFFFFF7F0, 0xFFB4532A, 0xFF352018, 0xFFD97742),
    ('Nuit argent', 0xFFF7F9FC, 0xFF263746, 0xFF101820, 0xFF71879A),
    ('Prune doux', 0xFFFFFAFC, 0xFF6D315E, 0xFF2B1726, 0xFFA85B8E),
  ];

  @override
  void initState() {
    super.initState();
    final eglise = widget.etat.church;
    _eglise.text = eglise?.nomAffiche ?? '';
    _lieu.text = eglise?.city ?? '';
    _sign1.text = widget.etat.user?.fullName ?? '';
    _sign2.text = 'Responsable';
    _date.text = _iso(widget.dateReference);
    _appliquerUsage(_usage, garderTextes: false);
    _membres = widget.membresExistants;
    _charger();
  }

  @override
  void dispose() {
    for (final c in [
      _eglise,
      _titre,
      _intro,
      _nomApercu,
      _texte,
      _date,
      _lieu,
      _sign1,
      _fonction1,
      _sign2,
      _fonction2,
      _rechercheMembre,
      _manuelPrenom,
      _manuelNom,
      _manuelComplement,
      _manuelDate,
      _rechercheRegistre,
      _verification,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _dateFr(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const mois = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    return '${d.day} ${mois[d.month - 1]} ${d.year}';
  }

  (String, String, String, String, String) get _usageActuel =>
      usagesCertificatsBureau.firstWhere((u) => u.$1 == _usage);

  String _nomTemplate(String id) =>
      templatesCertificatsBureau
          .where((t) => t.$1 == id)
          .map((t) => t.$2)
          .firstOrNull ??
      id;

  void _appliquerUsage(String usage, {required bool garderTextes}) {
    _usage = usage;
    final u = _usageActuel;
    _template = _defautsUsage[usage] ?? u.$3;
    if (!garderTextes) {
      _titre.text = u.$4;
      _texte.text = u.$5;
    }
  }

  Future<void> _charger() async {
    final api = widget.etat.api;
    final erreurs = <String>[];
    try {
      _modeles = await api.getModelesCertificats();
      for (final m in _modeles) {
        final defaut = '${m['defaut_usage'] ?? ''}';
        final template = '${m['template'] ?? ''}';
        if (defaut.isNotEmpty && template.isNotEmpty) {
          _defautsUsage[defaut] = template;
        }
      }
      _template = _defautsUsage[_usage] ?? _template;
    } catch (e) {
      erreurs.add('Modèles non chargés. $e');
    }
    try {
      _registre = await api.getCertificatsRegistre();
    } catch (e) {
      erreurs.add('Registre non chargé. $e');
    }
    if (_membres.isEmpty) {
      try {
        final page = await api.getMembers(limit: 100);
        _membres = [
          for (final m in page.membres)
            BureauMembre(
              id: m.id,
              nom: m.fullName,
              matricule: m.matricule,
              telephone: m.phone ?? '',
              email: m.email ?? '',
              departement: m.department ?? '',
              fonction: m.fonction ?? '',
              cellule: m.cellGroup ?? '',
              statut: m.status,
            ),
        ];
      } catch (e) {
        erreurs.add('Membres non chargés. $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _erreurApi = erreurs.isEmpty ? null : erreurs.join(' ');
    });
  }

  Map<String, dynamic> _configuration() => {
    'eglise': _eglise.text.trim(),
    'titre': _titre.text.trim(),
    'intro': _intro.text.trim(),
    'texte': _texte.text.trim(),
    'date': _date.text.trim(),
    'lieu': _lieu.text.trim(),
    'couleur': _couleur,
    'couleur_fond': _couleurFond,
    'couleur_cadre': _couleurCadre,
    'couleur_texte': _couleurTexte,
    'couleur_accent': _couleurAccent,
    'logo_echelle': _logoEchelle,
    'logo_position_x': _logoPositionX,
    'logo_position_y': _logoPositionY,
    'logo_marge': _logoMarge,
    'logo_fond_blanc': _logoFondBlanc,
    'motif': _motif,
    if (_motifBytes != null) 'motif_base64': base64Encode(_motifBytes!),
    if (_motifNom.isNotEmpty) 'motif_nom': _motifNom,
    'motif_taille': _motifTaille,
    'motif_opacite': _motifOpacite,
    'motif_position_x': _motifPositionX,
    'motif_position_y': _motifPositionY,
    'motif_repetition': _motifRepetition,
    'logo_style': _logoStyle,
    if (_logoBytes != null) 'logo_base64': base64Encode(_logoBytes!),
    if (_logoNom.isNotEmpty) 'logo_nom': _logoNom,
    'logo_visible': _logoVisible,
    'align_gauche': _alignGauche,
    'echelle_titre': _echelleTitre,
    'echelle_nom': _echelleNom,
    'sceau': _sceau,
    'qr': _qr,
    'signataire1': _sign1.text.trim(),
    'fonction1': _fonction1.text.trim(),
    'signataire2': _sign2.text.trim(),
    'fonction2': _fonction2.text.trim(),
    'deuxieme_signature': _deuxieme,
    'style_signature': _styleSignature,
  };

  void _appliquerModele(Map<String, dynamic> modele) {
    final configBrut = modele['configuration'];
    final config =
        configBrut is Map ? Map<String, dynamic>.from(configBrut) : modele;
    String texte(String cle, TextEditingController c) {
      final v = config[cle];
      if (v != null && '$v'.isNotEmpty) c.text = '$v';
      return c.text;
    }

    setState(() {
      _modeleId = '${modele['id'] ?? ''}'.isEmpty ? null : '${modele['id']}';
      _modeleNom = '${modele['nom'] ?? ''}';
      final usage = '${modele['usage'] ?? ''}';
      if (usagesCertificatsBureau.any((u) => u.$1 == usage)) _usage = usage;
      final template = '${modele['template'] ?? ''}';
      if (template.isNotEmpty) _template = template;
      texte('eglise', _eglise);
      texte('titre', _titre);
      texte('intro', _intro);
      texte('texte', _texte);
      texte('date', _date);
      texte('lieu', _lieu);
      texte('signataire1', _sign1);
      texte('fonction1', _fonction1);
      texte('signataire2', _sign2);
      texte('fonction2', _fonction2);
      _couleur = (config['couleur'] as num?)?.toInt() ?? _couleur;
      _couleurFond = (config['couleur_fond'] as num?)?.toInt() ?? _couleurFond;
      _couleurCadre = (config['couleur_cadre'] as num?)?.toInt() ?? _couleur;
      _couleurTexte =
          (config['couleur_texte'] as num?)?.toInt() ?? _couleurTexte;
      _couleurAccent = (config['couleur_accent'] as num?)?.toInt() ?? _couleur;
      _logoEchelle = (config['logo_echelle'] as num?)?.toDouble() ?? 1;
      _logoPositionX = (config['logo_position_x'] as num?)?.toDouble() ?? 0;
      _logoPositionY = (config['logo_position_y'] as num?)?.toDouble() ?? 0;
      _logoMarge = (config['logo_marge'] as num?)?.toDouble() ?? 6;
      _logoFondBlanc = config['logo_fond_blanc'] == true;
      _motif = '${config['motif'] ?? 'aucun'}';
      _motifNom = '${config['motif_nom'] ?? ''}';
      final motif64 = '${config['motif_base64'] ?? ''}';
      _motifBytes = motif64.isEmpty ? null : base64Decode(motif64);
      _motifTaille = (config['motif_taille'] as num?)?.toDouble() ?? 1;
      _motifOpacite = (config['motif_opacite'] as num?)?.toDouble() ?? 0.16;
      _motifPositionX = (config['motif_position_x'] as num?)?.toDouble() ?? 0;
      _motifPositionY = (config['motif_position_y'] as num?)?.toDouble() ?? 0;
      _motifRepetition = config['motif_repetition'] == true;
      _logoStyle = '${config['logo_style'] ?? _logoStyle}';
      _logoNom = '${config['logo_nom'] ?? ''}';
      final logo64 = '${config['logo_base64'] ?? ''}';
      if (logo64.isNotEmpty) {
        try {
          _logoBytes = base64Decode(logo64);
        } catch (_) {
          _logoBytes = null;
        }
      }
      _logoVisible = config['logo_visible'] != false;
      _alignGauche = config['align_gauche'] == true;
      _echelleTitre = (config['echelle_titre'] as num?)?.toDouble() ?? 1;
      _echelleNom = (config['echelle_nom'] as num?)?.toDouble() ?? 1;
      _sceau = config['sceau'] != false;
      _qr = config['qr'] != false;
      _deuxieme = config['deuxieme_signature'] != false;
      _styleSignature = '${config['style_signature'] ?? 'cursive'}';
      _etape = 1;
    });
  }

  String _substituer(String texte, _BeneficiaireCertificat? b) {
    final valeurs = <String, String>{
      'nom': b?.nom ?? _nomApercu.text.trim(),
      'date': _dateFr(
        (b?.dateEvenement.isNotEmpty ?? false)
            ? b!.dateEvenement
            : _date.text.trim(),
      ),
      'lieu': _lieu.text.trim(),
      'église': _eglise.text.trim(),
      'eglise': _eglise.text.trim(),
      'pasteur': _sign1.text.trim(),
      'promotion':
          (b?.promotion.isNotEmpty ?? false) ? b!.promotion : 'la promotion',
      'numéro': 'CERT-…',
      'numero': 'CERT-…',
      'matricule': b?.matricule ?? '',
      'complement': b?.complement ?? '',
    };
    var sortie = texte;
    valeurs.forEach((cle, valeur) {
      sortie = sortie.replaceAll('{{$cle}}', valeur);
    });
    return sortie;
  }

  CertificatPagePdf _pagePdf(
    _BeneficiaireCertificat? b, {
    String numero = 'APERCU',
    Map<String, dynamic>? configRegistre,
    String? templateRegistre,
    String? usageRegistre,
    String? jetonVerification,
  }) {
    // Page depuis configuration registre si fournie, sinon éditeur.
    if (configRegistre != null && configRegistre.isNotEmpty) {
      final c = configRegistre;
      String v(String cle, String repli) =>
          '${c[cle] ?? ''}'.isEmpty ? repli : '${c[cle]}';
      Uint8List? decoder(String cle) {
        final valeur = '${c[cle] ?? ''}';
        if (valeur.isEmpty) return null;
        try {
          return base64Decode(valeur);
        } catch (_) {
          return null;
        }
      }

      final logo = decoder('logo_base64');
      final motif = decoder('motif_base64');
      return CertificatPagePdf(
        template: templateRegistre ?? _template,
        couleur: (c['couleur'] as num?)?.toInt() ?? _couleur,
        eglise: v('eglise', _eglise.text.trim()),
        titre: v('titre', _titre.text.trim()),
        intro: v('intro', _intro.text.trim()),
        nom: b?.nom ?? _nomApercu.text.trim(),
        texte: _substituer(v('texte', _texte.text.trim()), b),
        lieuDate:
            '${v('lieu', _lieu.text.trim())}, le '
            '${_dateFr(v('date', _date.text.trim()))}',
        signataire1: v('signataire1', _sign1.text.trim()),
        fonction1: v('fonction1', _fonction1.text.trim()),
        signataire2: v('signataire2', _sign2.text.trim()),
        fonction2: v('fonction2', _fonction2.text.trim()),
        deuxiemeSignature: c['deuxieme_signature'] != false,
        styleSignature: v('style_signature', _styleSignature),
        sceau: c['sceau'] != false,
        numero: numero,
        qrPayload:
            c['qr'] == false || numero == 'APERCU'
                ? (_qr && numero != 'APERCU'
                    ? payloadVerificationCertificat(
                      widget.etat.api.baseUrl,
                      jetonVerification ?? numero,
                    )
                    : null)
                : payloadVerificationCertificat(
                  widget.etat.api.baseUrl,
                  jetonVerification ?? numero,
                ),
        logoBytes: logo,
        logoVisible: c['logo_visible'] != false,
        alignGauche: c['align_gauche'] == true,
        echelleTitre: (c['echelle_titre'] as num?)?.toDouble() ?? 1,
        echelleNom: (c['echelle_nom'] as num?)?.toDouble() ?? 1,
        couleurFond: (c['couleur_fond'] as num?)?.toInt() ?? _couleurFond,
        couleurCadre: (c['couleur_cadre'] as num?)?.toInt(),
        couleurTexte: (c['couleur_texte'] as num?)?.toInt() ?? _couleurTexte,
        couleurAccent: (c['couleur_accent'] as num?)?.toInt(),
        logoEchelle: (c['logo_echelle'] as num?)?.toDouble() ?? 1,
        logoPositionX: (c['logo_position_x'] as num?)?.toDouble() ?? 0,
        logoPositionY: (c['logo_position_y'] as num?)?.toDouble() ?? 0,
        logoMarge: (c['logo_marge'] as num?)?.toDouble() ?? 6,
        logoFondBlanc: c['logo_fond_blanc'] == true,
        motif: v('motif', 'aucun'),
        motifBytes: motif,
        motifTaille: (c['motif_taille'] as num?)?.toDouble() ?? 1,
        motifOpacite: (c['motif_opacite'] as num?)?.toDouble() ?? 0.16,
        motifPositionX: (c['motif_position_x'] as num?)?.toDouble() ?? 0,
        motifPositionY: (c['motif_position_y'] as num?)?.toDouble() ?? 0,
        motifRepetition: c['motif_repetition'] == true,
      );
    }
    return CertificatPagePdf(
      template: _template,
      couleur: _couleur,
      eglise: _eglise.text.trim(),
      titre: _titre.text.trim(),
      intro: _intro.text.trim(),
      nom: b?.nom ?? _nomApercu.text.trim(),
      texte: _substituer(_texte.text.trim(), b),
      lieuDate: '${_lieu.text.trim()}, le ${_dateFr(_date.text.trim())}',
      signataire1: _sign1.text.trim(),
      fonction1: _fonction1.text.trim(),
      signataire2: _sign2.text.trim(),
      fonction2: _fonction2.text.trim(),
      deuxiemeSignature: _deuxieme,
      styleSignature: _styleSignature,
      sceau: _sceau,
      numero: numero,
      qrPayload:
          _qr && numero != 'APERCU'
              ? payloadVerificationCertificat(
                widget.etat.api.baseUrl,
                jetonVerification ?? numero,
              )
              : null,
      logoBytes: _logoBytes,
      logoVisible: _logoVisible,
      alignGauche: _alignGauche,
      echelleTitre: _echelleTitre,
      echelleNom: _echelleNom,
      couleurFond: _couleurFond,
      couleurCadre: _couleurCadre,
      couleurTexte: _couleurTexte,
      couleurAccent: _couleurAccent,
      logoEchelle: _logoEchelle,
      logoPositionX: _logoPositionX,
      logoPositionY: _logoPositionY,
      logoMarge: _logoMarge,
      logoFondBlanc: _logoFondBlanc,
      motif: _motif,
      motifBytes: _motifBytes,
      motifTaille: _motifTaille,
      motifOpacite: _motifOpacite,
      motifPositionX: _motifPositionX,
      motifPositionY: _motifPositionY,
      motifRepetition: _motifRepetition,
    );
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(widget.marge, 10, widget.marge, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Certificats et diplômes',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        color: BureauCouleurs.texte,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Templates personnalisables, A4 paysage, registre QR',
                      style: TextStyle(
                        fontSize: 13,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: () {
                  setState(() => _chargement = true);
                  _charger();
                },
                icon: const Icon(Icons.refresh_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: _etapeCarte(i)),
              ],
            ],
          ),
          if (_erreurApi != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: BureauCouleurs.bleuDoux,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: BureauCouleurs.bordure),
              ),
              child: Text(
                _erreurApi!,
                style: const TextStyle(fontSize: 12.5),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(
            child:
                _chargement
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                      child: switch (_etape) {
                        0 => _galerie(),
                        1 => _editeur(),
                        2 => _generation(),
                        _ => _registrePage(),
                      },
                    ),
          ),
        ],
      ),
    );
  }

  Widget _etapeCarte(int i) {
    const etapes = [
      ('Galerie', 'Choisir un template'),
      ('Modifier', 'Texte, couleurs, logo'),
      ('Générer', 'Un, ou un lot complet'),
      ('Registre', 'Numéros et QR de contrôle'),
    ];
    final actif = _etape == i;
    return Material(
      color: actif ? BureauCouleurs.bleu : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _etape = i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: actif ? BureauCouleurs.bleu : BureauCouleurs.bordure,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: actif ? Colors.white : BureauCouleurs.bleuDoux,
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color:
                        actif ? BureauCouleurs.bleu : BureauCouleurs.bleuFonce,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      etapes[i].$1,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: actif ? Colors.white : BureauCouleurs.texte,
                      ),
                    ),
                    Text(
                      etapes[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: actif ? Colors.white70 : BureauCouleurs.attenue,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _panneau({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BureauCouleurs.bordure),
      ),
      child: child,
    );
  }

  Widget _galerie() {
    final recherche = normaliserRecherche(_rechercheTemplate);
    final templates =
        templatesCertificatsBureau.where((t) {
          if (_categorie != 'Tous' && _categorie != 'Mes modèles') {
            if (t.$4 != _categorie) return false;
          }
          if (recherche.isEmpty) return true;
          return normaliserRecherche('${t.$2} ${t.$3}').contains(recherche);
        }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panneau(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Usage du certificat',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              const Text(
                'Chaque usage garde son modèle par défaut. '
                'Touchez un usage pour voir son modèle.',
                style: TextStyle(fontSize: 12.5, color: BureauCouleurs.attenue),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final u in usagesCertificatsBureau) ...[
                    if (u != usagesCertificatsBureau.first)
                      const SizedBox(width: 10),
                    Expanded(child: _usageCarte(u)),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _chiffre(
              '${templatesCertificatsBureau.length}',
              'Templates premium',
            ),
            const SizedBox(width: 10),
            _chiffre('${usagesCertificatsBureau.length}', 'Usages couverts'),
            const SizedBox(width: 10),
            _chiffre('${_modeles.length}', 'Modèles enregistrés'),
            const SizedBox(width: 10),
            _chiffre('${_registre.length}', 'Certificats au registre'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final c in const [
              'Tous',
              'Classique',
              'Moderne',
              'Élégant',
              'Minimal',
              'Mes modèles',
            ]) ...[
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(c, style: const TextStyle(fontSize: 12.5)),
                  selected: _categorie == c,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _categorie = c),
                ),
              ),
            ],
            const Spacer(),
            SizedBox(
              width: 240,
              height: 36,
              child: TextField(
                onChanged: (v) => setState(() => _rechercheTemplate = v),
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Rechercher un template',
                  prefixIcon: Icon(Icons.search_rounded, size: 17),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_categorie == 'Mes modèles')
          _mesModeles()
        else
          LayoutBuilder(
            builder: (context, contraintes) {
              final colonnes =
                  contraintes.maxWidth >= 1080
                      ? 3
                      : contraintes.maxWidth >= 700
                      ? 2
                      : 1;
              final largeur =
                  (contraintes.maxWidth - (colonnes - 1) * 12) / colonnes;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final t in templates)
                    SizedBox(width: largeur, child: _templateCarte(t)),
                  if (templates.isEmpty)
                    const Text(
                      'Aucun template pour cette recherche.',
                      style: TextStyle(color: BureauCouleurs.attenue),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 12),
        const Text(
          'Couleurs et motifs au choix de l’église. Format A4 paysage, '
          'prêt pour impression et PDF. Le même modèle sert au baptême, '
          'à l’anniversaire, au mariage, au diplôme et à la promotion.',
          style: TextStyle(fontSize: 12.5, color: BureauCouleurs.attenue),
        ),
      ],
    );
  }

  Widget _usageCarte((String, String, String, String, String) u) {
    final actif = _usage == u.$1;
    return Material(
      color: actif ? BureauCouleurs.bleuDoux : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _appliquerUsage(u.$1, garderTextes: false)),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: actif ? BureauCouleurs.bleu : BureauCouleurs.bordure,
              width: actif ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                u.$2,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Modèle : ${_nomTemplate(_defautsUsage[u.$1] ?? u.$3)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chiffre(String valeur, String libelle) {
    return Expanded(
      child: _panneau(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Text(
              valeur,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: BureauCouleurs.bleuFonce,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                libelle,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _templateCarte((String, String, String, String) t) {
    final defaut = _defautsUsage[_usage] == t.$1;
    return _panneau(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap:
                () => setState(() {
                  _template = t.$1;
                  _modeleId = null;
                  _modeleNom = '';
                  _etape = 1;
                }),
            child: _apercu(template: t.$1),
          ),
          const SizedBox(height: 10),
          Text(
            t.$2,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          Text(
            t.$3,
            style: const TextStyle(
              fontSize: 12.5,
              color: BureauCouleurs.attenue,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Chip(
                label: Text(t.$4, style: const TextStyle(fontSize: 11.5)),
                visualDensity: VisualDensity.compact,
              ),
              if (defaut) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Modèle ${_usageActuel.$2} par défaut',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: BureauCouleurs.bleuFonce,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed:
                      () => setState(() {
                        _template = t.$1;
                        _modeleId = null;
                        _modeleNom = '';
                        _etape = 1;
                      }),
                  child: const Text('Choisir et modifier'),
                ),
              ),
              if (!defaut) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => _definirDefaut(t.$1),
                  child: const Text('Par défaut'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _definirDefaut(String template) async {
    setState(() => _defautsUsage[_usage] = template);
    if (_modeleId != null && _template == template) {
      try {
        await widget.etat.api.modifierModeleCertificat(_modeleId!, {
          'defaut_usage': _usage,
        });
      } catch (e) {
        _message('Défaut gardé ici, API refusé. $e');
        return;
      }
    }
    _message(
      '${_nomTemplate(template)} défini par défaut pour ${_usageActuel.$2}.',
    );
  }

  Widget _mesModeles() {
    if (_modeles.isEmpty) {
      return _panneau(
        child: const Text(
          'Aucun modèle enregistré. Choisissez un template, '
          'modifiez le texte, puis Enregistrer le modèle.',
          style: TextStyle(color: BureauCouleurs.attenue),
        ),
      );
    }
    return Column(
      children: [
        for (final m in _modeles)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _panneau(
              child: Row(
                children: [
                  SizedBox(
                    width: 210,
                    child: _apercu(template: '${m['template'] ?? 'royal'}'),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${m['nom'] ?? 'Modèle sans nom'}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${_nomTemplate('${m['template'] ?? ''}')} · '
                          '${m['usage'] ?? ''}'
                          '${'${m['defaut_usage'] ?? ''}'.isEmpty ? '' : ' · défaut ${m['defaut_usage']}'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: BureauCouleurs.attenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => _appliquerModele(m),
                    child: const Text('Choisir et modifier'),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Supprimer le modèle',
                    onPressed: () => _supprimerModele(m),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: BureauCouleurs.rouge,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _supprimerModele(Map<String, dynamic> modele) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Supprimer le modèle'),
            content: Text('Supprimer ${modele['nom'] ?? 'ce modèle'} ?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
    );
    if (ok != true) return;
    try {
      await widget.etat.api.supprimerModeleCertificat('${modele['id']}');
      setState(
        () =>
            _modeles = _modeles.where((m) => m['id'] != modele['id']).toList(),
      );
      _message('Modèle supprimé.');
    } catch (e) {
      _message('Suppression refusée. $e');
    }
  }

  /// Aperçu A4 paysage fidèle, échelle selon largeur.
  /// Zone sûre bas, coordonnées A4 842 x 595. Signatures et
  /// sceau bas à 96, numéro et Vérifier bas à 62, au-dessus
  /// du cadre intérieur le plus haut, 51. Même géométrie
  /// galerie, éditeur et PDF. Tailles en échelle pure, sans
  /// constante ajoutée, sinon la miniature déborde.
  Widget _apercu({String? template, _BeneficiaireCertificat? b}) {
    final couleur = Color(_couleurCadre);
    final accent = Color(_couleurAccent);
    final texteCouleur = Color(_couleurTexte);
    return AspectRatio(
      aspectRatio: 297 / 210,
      child: LayoutBuilder(
        builder: (context, contraintes) {
          final s = contraintes.maxWidth / 842;
          final decalage = (template ?? _template) == 'bande' ? 62 * s : 0.0;
          final align =
              _alignGauche
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center;
          final texteAlign = _alignGauche ? TextAlign.left : TextAlign.center;
          return Container(
            decoration: BoxDecoration(
              color: Color(_couleurFond),
              border: Border.all(color: BureauCouleurs.bordure),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _DecorCertificatPainter(
                      template ?? _template,
                      couleur,
                      fond: Color(_couleurFond),
                      accent: accent,
                      motif: _motif,
                      motifOpacite: _motifOpacite,
                      motifTaille: _motifTaille,
                      motifPosition: Offset(_motifPositionX, _motifPositionY),
                    ),
                  ),
                ),
                if (_motif == 'personnel' && _motifBytes != null)
                  Positioned.fill(
                    child: Opacity(
                      opacity: _motifOpacite.clamp(0, 1).toDouble(),
                      child:
                          _motifRepetition
                              ? Image.memory(
                                _motifBytes!,
                                fit: BoxFit.none,
                                repeat: ImageRepeat.repeat,
                                alignment: Alignment(
                                  _motifPositionX / 421,
                                  _motifPositionY / 297,
                                ),
                              )
                              : Transform.translate(
                                offset: Offset(
                                  _motifPositionX * s,
                                  -_motifPositionY * s,
                                ),
                                child: Center(
                                  child: Image.memory(
                                    _motifBytes!,
                                    width: 260 * _motifTaille * s,
                                    height: 260 * _motifTaille * s,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    92 * s + decalage,
                    // Horizon, logo centré médaillon bandeau,
                    // église sous le bandeau, jamais recouverte.
                    ((template ?? _template) == 'horizon'
                            ? (_logoVisible ? 72 : 112)
                            : 26) *
                        s,
                    92 * s,
                    96 * s,
                  ),
                  child: Column(
                    crossAxisAlignment: align,
                    children: [
                      if (_logoVisible)
                        SizedBox(
                          height: 56 * _logoEchelle * s,
                          child: Align(
                            alignment: Alignment(
                              (_logoPositionX / 300).clamp(-1, 1).toDouble(),
                              (-_logoPositionY / 80).clamp(-1, 1).toDouble(),
                            ),
                            child: Container(
                              key: const Key('certificat-logo-zone-sure'),
                              width:
                                  ((template ?? _template) == 'horizon'
                                      ? 92
                                      : 150) *
                                  _logoEchelle *
                                  s,
                              height: 56 * _logoEchelle * s,
                              padding: EdgeInsets.all(_logoMarge * s),
                              decoration: BoxDecoration(
                                color:
                                    _logoFondBlanc
                                        ? Colors.white
                                        : Colors.transparent,
                              ),
                              child: CustomPaint(
                                foregroundPainter: _ZoneSurePainter(accent),
                                child: Center(
                                  child:
                                      _logoBytes != null
                                          ? Image.memory(
                                            _logoBytes!,
                                            fit: BoxFit.contain,
                                            alignment: Alignment.center,
                                          )
                                          : Icon(
                                            switch (_logoStyle) {
                                              'globe' => Icons.public_rounded,
                                              'monogramme' => Icons.abc_rounded,
                                              _ => Icons.flutter_dash_rounded,
                                            },
                                            size: 40 * _logoEchelle * s,
                                            color: accent,
                                          ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Horizon, église sous le médaillon bandeau.
                      SizedBox(
                        height:
                            ((template ?? _template) == 'horizon' ? 20 : 2) * s,
                      ),
                      Text(
                        _eglise.text.trim().toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: texteAlign,
                        style: TextStyle(
                          fontSize: 13 * s,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          letterSpacing: 1.2 * s,
                        ),
                      ),
                      SizedBox(height: 5 * s),
                      Text(
                        _titre.text.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: texteAlign,
                        style: TextStyle(
                          fontSize: (34 * _echelleTitre) * s,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: texteCouleur,
                        ),
                      ),
                      SizedBox(height: 8 * s),
                      Text(
                        _intro.text.trim(),
                        style: TextStyle(
                          fontSize: 14 * s,
                          height: 1.2,
                          fontStyle: FontStyle.italic,
                          color: BureauCouleurs.texte,
                        ),
                      ),
                      SizedBox(height: 8 * s),
                      Text(
                        b?.nom ?? _nomApercu.text.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: texteAlign,
                        style: TextStyle(
                          fontSize: (38 * _echelleNom) * s,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          fontStyle: FontStyle.italic,
                          color: BureauCouleurs.texte,
                        ),
                      ),
                      Container(
                        width: 300 * s,
                        height: 1.4 * s,
                        color: accent,
                        margin: EdgeInsets.symmetric(vertical: 6 * s),
                      ),
                      Text(
                        _substituer(_texte.text.trim(), b),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: texteAlign,
                        style: TextStyle(
                          fontSize: 14.5 * s,
                          height: 1.35,
                          color: texteCouleur,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_lieu.text.trim()}, le ${_dateFr(_date.text.trim())}',
                        style: TextStyle(
                          fontSize: 12.5 * s,
                          height: 1.2,
                          fontStyle: FontStyle.italic,
                          color: BureauCouleurs.attenue,
                        ),
                      ),
                      SizedBox(height: 8 * s),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (_deuxieme)
                            Expanded(
                              child: _signatureApercu(
                                _sign2.text.trim(),
                                _fonction2.text.trim(),
                                s,
                                template: template ?? _template,
                              ),
                            ),
                          if (_sceau)
                            Container(
                              width: 84 * s,
                              height: 84 * s,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: accent, width: 1.8),
                              ),
                              child: Center(
                                child: Text(
                                  'E-SYSTEM\nCHURCH\nCERTIFIÉ',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 8.5 * s,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                          Expanded(
                            child: _signatureApercu(
                              _sign1.text.trim(),
                              _fonction1.text.trim(),
                              s,
                              template: template ?? _template,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left:
                      (switch (template ?? _template) {
                        'bande' => 152,
                        'arche' => 98,
                        _ => 58,
                      }) *
                      s,
                  bottom: 62 * s,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 6 * s,
                      vertical: 2 * s,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(4 * s),
                    ),
                    child: Text(
                      'N° CERT-…',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.5 * s,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ),
                ),
                if (_qr)
                  Positioned(
                    right: ((template ?? _template) == 'arche' ? 96 : 58) * s,
                    bottom: 62 * s,
                    child: Column(
                      children: [
                        QrImageView(
                          data: payloadVerificationCertificat(
                            widget.etat.api.baseUrl,
                            'CERT-0000',
                          ),
                          size: 58 * s,
                          padding: EdgeInsets.zero,
                        ),
                        SizedBox(height: 2 * s),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6 * s,
                            vertical: 2 * s,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(4 * s),
                          ),
                          child: Text(
                            'Vérifier',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 8.5 * s,
                              height: 1.2,
                              color: BureauCouleurs.attenue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _signatureApercu(
    String nom,
    String fonction,
    double s, {
    String template = '',
  }) {
    Widget ligne(String texte, TextStyle style) {
      return SizedBox(
        width: 220 * s,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(texte, maxLines: 1, style: style),
        ),
      );
    }

    return Column(
      children: [
        if (_styleSignature != 'sans')
          ligne(
            nom,
            TextStyle(
              fontSize: 19 * s,
              height: 1.2,
              fontStyle:
                  _styleSignature == 'cursive'
                      ? FontStyle.italic
                      : FontStyle.normal,
              color: Color(_couleurAccent),
            ),
          ),
        Container(
          width: (template == 'bande' || template == 'arche' ? 128 : 184) * s,
          height: 1,
          color: BureauCouleurs.attenue,
          margin: EdgeInsets.symmetric(vertical: 5 * s),
        ),
        ligne(
          nom,
          TextStyle(fontSize: 12 * s, height: 1.2, fontWeight: FontWeight.w700),
        ),
        ligne(
          fonction,
          TextStyle(
            fontSize: 10.5 * s,
            height: 1.2,
            color: BureauCouleurs.attenue,
          ),
        ),
      ],
    );
  }

  Widget _champ(
    TextEditingController controleur,
    String libelle, {
    int lignes = 1,
    String? aide,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controleur,
        maxLines: lignes,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: libelle,
          helperText: aide,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  Widget _editeur() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _modeleNom.isEmpty
                              ? _nomTemplate(_template)
                              : _modeleNom,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Usage ${_usageActuel.$2}. Aperçu en direct.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: BureauCouleurs.attenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'A4 paysage · 297 × 210 mm',
                    style: TextStyle(
                      fontSize: 12,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _apercu(),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _enregistrerModele,
                    icon: const Icon(Icons.save_rounded, size: 17),
                    label: const Text('Enregistrer le modèle'),
                  ),
                  OutlinedButton.icon(
                    onPressed:
                        _defautsUsage[_usage] == _template
                            ? null
                            : () => _definirDefaut(_template),
                    icon: const Icon(Icons.star_rounded, size: 17),
                    label: Text(
                      _defautsUsage[_usage] == _template
                          ? 'Modèle ${_usageActuel.$2} par défaut'
                          : 'Définir pour cet usage',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => setState(() => _etape = 2),
                    icon: const Icon(Icons.badge_rounded, size: 17),
                    label: const Text('Générer des certificats'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: 372,
          child: _panneau(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Texte',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                _champ(_eglise, 'Nom de l’église'),
                _champ(_titre, 'Titre du certificat'),
                _champ(_intro, 'Phrase d’introduction'),
                _champ(_nomApercu, 'Nom affiché en aperçu'),
                _champ(_texte, 'Texte du certificat', lignes: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final v in const [
                      '{{nom}}',
                      '{{date}}',
                      '{{lieu}}',
                      '{{église}}',
                      '{{pasteur}}',
                      '{{promotion}}',
                      '{{numéro}}',
                    ])
                      ActionChip(
                        label: Text(v, style: const TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _insererVariable(v),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Touchez une variable pour l’insérer. Elle sera '
                  'remplacée automatiquement à la génération.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: BureauCouleurs.attenue,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _champ(_date, 'Date', aide: 'AAAA-MM-JJ')),
                    const SizedBox(width: 10),
                    Expanded(child: _champ(_lieu, 'Lieu')),
                  ],
                ),
                const Divider(height: 24),
                const Text(
                  'Style',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Palettes prêtes',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final palette in _palettes)
                      ChoiceChip(
                        label: Text(palette.$1),
                        selected:
                            _couleurFond == palette.$2 &&
                            _couleurCadre == palette.$3 &&
                            _couleurTexte == palette.$4 &&
                            _couleurAccent == palette.$5,
                        avatar: SizedBox(
                          width: 17,
                          height: 17,
                          child: Stack(
                            children: [
                              for (var i = 0; i < 3; i++)
                                Positioned(
                                  left: i * 4.0,
                                  top: 3,
                                  child: Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: Color(
                                        [palette.$2, palette.$3, palette.$5][i],
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: BureauCouleurs.bordure,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        onSelected:
                            (_) => setState(() {
                              _couleurFond = palette.$2;
                              _couleurCadre = palette.$3;
                              _couleurTexte = palette.$4;
                              _couleurAccent = palette.$5;
                              _couleur = palette.$3;
                            }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Couleur libre',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _boutonCouleur(
                      'Fond',
                      _couleurFond,
                      (v) => _couleurFond = v,
                    ),
                    _boutonCouleur('Cadre', _couleurCadre, (v) {
                      _couleurCadre = v;
                      _couleur = v;
                    }),
                    _boutonCouleur(
                      'Texte',
                      _couleurTexte,
                      (v) => _couleurTexte = v,
                    ),
                    _boutonCouleur(
                      'Accents',
                      _couleurAccent,
                      (v) => _couleurAccent = v,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _contraste(_couleurTexte, _couleurFond) >= 4.5
                      ? 'Contraste texte lisible.'
                      : 'Contraste faible. Choisissez un texte plus foncé ou un fond plus clair.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color:
                        _contraste(_couleurTexte, _couleurFond) >= 4.5
                            ? BureauCouleurs.attenue
                            : Colors.red.shade700,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Divider(height: 24),
                const Text(
                  'Motif',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final motif in const [
                      ('aucun', 'Aucun'),
                      ('points', 'Points'),
                      ('lignes', 'Lignes'),
                      ('cercles', 'Cercles'),
                      ('feuilles', 'Feuilles'),
                      ('croix', 'Croix'),
                      ('personnel', 'Personnel'),
                    ])
                      ChoiceChip(
                        label: Text(motif.$2),
                        selected: _motif == motif.$1,
                        onSelected: (_) => setState(() => _motif = motif.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _importerMotif,
                  icon: const Icon(Icons.image_rounded, size: 17),
                  label: Text(
                    _motifNom.isEmpty
                        ? 'Importer un motif ou fond'
                        : 'Motif importé : $_motifNom',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_motifBytes != null)
                  TextButton(
                    onPressed:
                        () => setState(() {
                          _motifBytes = null;
                          _motifNom = '';
                          if (_motif == 'personnel') _motif = 'aucun';
                        }),
                    child: const Text('Retirer le motif importé'),
                  ),
                _curseur(
                  'Taille motif',
                  _motifTaille,
                  (v) => _motifTaille = v,
                  min: 0.3,
                  max: 3,
                ),
                _curseur(
                  'Opacité motif',
                  _motifOpacite,
                  (v) => _motifOpacite = v,
                  min: 0,
                  max: 1,
                ),
                _curseur(
                  'Position motif horizontale',
                  _motifPositionX,
                  (v) => _motifPositionX = v,
                  min: -300,
                  max: 300,
                  suffixe: ' pt',
                ),
                _curseur(
                  'Position motif verticale',
                  _motifPositionY,
                  (v) => _motifPositionY = v,
                  min: -200,
                  max: 200,
                  suffixe: ' pt',
                ),
                _interrupteur(
                  'Répétition motif',
                  'Motif répété sur toute la page',
                  _motifRepetition,
                  (v) => _motifRepetition = v,
                ),
                const SizedBox(height: 14),
                const Text(
                  'Logo de l’église',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    textStyle: WidgetStatePropertyAll(
                      TextStyle(fontSize: 12.5),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(value: 'colombe', label: Text('Colombe')),
                    ButtonSegment(value: 'globe', label: Text('Globe')),
                    ButtonSegment(
                      value: 'monogramme',
                      label: Text('Monogramme'),
                    ),
                  ],
                  selected: {_logoStyle},
                  onSelectionChanged:
                      (v) => setState(() => _logoStyle = v.first),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _importerLogo,
                  icon: const Icon(Icons.upload_rounded, size: 17),
                  label: Text(
                    _logoNom.isEmpty
                        ? 'Importer le logo de l’église'
                        : 'Logo importé : $_logoNom',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_logoBytes != null)
                  TextButton(
                    onPressed:
                        () => setState(() {
                          _logoBytes = null;
                          _logoNom = '';
                        }),
                    child: const Text('Retirer le logo importé'),
                  ),
                _curseur(
                  'Taille logo entier',
                  _logoEchelle,
                  (v) => _logoEchelle = v,
                  min: 0.4,
                  max: 1.8,
                ),
                _curseur(
                  'Position logo horizontale',
                  _logoPositionX,
                  (v) => _logoPositionX = v,
                  min: -300,
                  max: 300,
                  suffixe: ' pt',
                ),
                _curseur(
                  'Position logo verticale',
                  _logoPositionY,
                  (v) => _logoPositionY = v,
                  min: -80,
                  max: 80,
                  suffixe: ' pt',
                ),
                _curseur(
                  'Marge logo',
                  _logoMarge,
                  (v) => _logoMarge = v,
                  min: 0,
                  max: 24,
                  suffixe: ' pt',
                ),
                const Text(
                  'Fond logo',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Transparent')),
                    ButtonSegment(value: true, label: Text('Blanc')),
                  ],
                  selected: {_logoFondBlanc},
                  onSelectionChanged:
                      (v) => setState(() => _logoFondBlanc = v.first),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Logo toujours entier, jamais coupé. Cadre, zone sûre.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: BureauCouleurs.attenue,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Alignement du texte',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Centré')),
                    ButtonSegment(value: true, label: Text('À gauche')),
                  ],
                  selected: {_alignGauche},
                  onSelectionChanged:
                      (v) => setState(() => _alignGauche = v.first),
                ),
                const SizedBox(height: 12),
                _curseur(
                  'Taille du titre',
                  _echelleTitre,
                  (v) => _echelleTitre = v,
                ),
                _curseur('Taille du nom', _echelleNom, (v) => _echelleNom = v),
                _interrupteur(
                  'Sceau de l’église',
                  'Tampon rond au centre bas',
                  _sceau,
                  (v) => _sceau = v,
                ),
                _interrupteur(
                  'QR de vérification',
                  'Contrôle du numéro au registre',
                  _qr,
                  (v) => _qr = v,
                ),
                _interrupteur(
                  'Logo visible',
                  'En haut du certificat',
                  _logoVisible,
                  (v) => _logoVisible = v,
                ),
                const Divider(height: 24),
                const Text(
                  'Signature',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                _champ(_sign1, 'Signataire principal'),
                _champ(_fonction1, 'Fonction'),
                const Text(
                  'Style de signature',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    textStyle: WidgetStatePropertyAll(
                      TextStyle(fontSize: 12.5),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(value: 'cursive', label: Text('Signature')),
                    ButtonSegment(value: 'serif', label: Text('Signature')),
                    ButtonSegment(value: 'sans', label: Text('Sans')),
                  ],
                  selected: {_styleSignature},
                  onSelectionChanged:
                      (v) => setState(() => _styleSignature = v.first),
                ),
                const SizedBox(height: 8),
                _interrupteur(
                  'Deuxième signature',
                  'Exemple témoin ou responsable',
                  _deuxieme,
                  (v) => _deuxieme = v,
                ),
                if (_deuxieme) ...[
                  _champ(_sign2, 'Deuxième signataire'),
                  _champ(_fonction2, 'Fonction'),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  double _contraste(int a, int b) {
    double lum(int v) {
      double canal(int x) {
        final s = x / 255;
        return s <= 0.03928
            ? s / 12.92
            : ((s + 0.055) / 1.055) * ((s + 0.055) / 1.055);
      }

      return 0.2126 * canal((v >> 16) & 255) +
          0.7152 * canal((v >> 8) & 255) +
          0.0722 * canal(v & 255);
    }

    final x = lum(a), y = lum(b);
    return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
  }

  Widget _boutonCouleur(String libelle, int valeur, void Function(int) maj) {
    return OutlinedButton.icon(
      onPressed: () async {
        final controleur = TextEditingController(
          text:
              '#${(valeur & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
        );
        final choix = await showDialog<int>(
          context: context,
          builder:
              (context) => AlertDialog(
                title: Text('Couleur $libelle'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in const [
                          0xFFFFFFFF,
                          0xFFFFF8EE,
                          0xFF1463D8,
                          0xFF0B2E5B,
                          0xFF7A1F2B,
                          0xFFB7791F,
                          0xFF176B4D,
                          0xFFB4532A,
                          0xFF263746,
                          0xFF6D315E,
                          0xFF111111,
                        ])
                          InkWell(
                            onTap: () => Navigator.pop(context, c),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Color(c),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: BureauCouleurs.bordure,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: controleur,
                      decoration: const InputDecoration(
                        labelText: 'Hexadécimal',
                        hintText: '#1463D8',
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    onPressed: () {
                      final brut = controleur.text.trim().replaceAll('#', '');
                      final parsed = int.tryParse(brut, radix: 16);
                      Navigator.pop(
                        context,
                        parsed == null ? null : 0xFF000000 | parsed,
                      );
                    },
                    child: const Text('Appliquer'),
                  ),
                ],
              ),
        );
        if (choix != null && mounted) setState(() => maj(choix));
      },
      icon: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: Color(valeur),
          shape: BoxShape.circle,
          border: Border.all(color: BureauCouleurs.bordure),
        ),
      ),
      label: Text(libelle),
    );
  }

  Widget _curseur(
    String libelle,
    double valeur,
    void Function(double) maj, {
    double min = 0.7,
    double max = 1.3,
    String suffixe = ' %',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                libelle,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              suffixe == ' %'
                  ? '${(valeur * 100).round()} %'
                  : '${valeur.round()}$suffixe',
            ),
          ],
        ),
        Slider(
          value: valeur.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: 60,
          onChanged: (v) => setState(() => maj(v)),
        ),
      ],
    );
  }

  Widget _interrupteur(
    String libelle,
    String detail,
    bool valeur,
    void Function(bool) maj,
  ) {
    return Material(
      color: Colors.transparent,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(
          libelle,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          detail,
          style: const TextStyle(fontSize: 11.5, color: BureauCouleurs.attenue),
        ),
        value: valeur,
        onChanged: (v) => setState(() => maj(v)),
      ),
    );
  }

  void _insererVariable(String variable) {
    final selection = _texte.selection;
    final texte = _texte.text;
    final debut = selection.start < 0 ? texte.length : selection.start;
    final fin = selection.end < 0 ? texte.length : selection.end;
    final nouveau = texte.replaceRange(debut, fin, variable);
    _texte.value = TextEditingValue(
      text: nouveau,
      selection: TextSelection.collapsed(offset: debut + variable.length),
    );
    setState(() {});
  }

  Future<void> _importerLogo() async {
    final resultat = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    final fichier = resultat?.files.firstOrNull;
    if (!mounted || fichier == null || fichier.bytes == null) return;
    if (fichier.bytes!.length > 8 * 1024 * 1024) {
      _message('Logo trop lourd, maximum 8 Mo.');
      return;
    }
    setState(() {
      _logoBytes = fichier.bytes;
      _logoNom = fichier.name;
      _logoVisible = true;
    });
    _message('Logo importé entier, visible aperçu et PDF.');
  }

  Future<void> _importerMotif() async {
    final resultat = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    final fichier = resultat?.files.firstOrNull;
    if (!mounted || fichier == null || fichier.bytes == null) return;
    if (fichier.bytes!.length > 8 * 1024 * 1024) {
      _message('Motif trop lourd, maximum 8 Mo.');
      return;
    }
    setState(() {
      _motifBytes = fichier.bytes;
      _motifNom = fichier.name;
      _motif = 'personnel';
    });
    _message('Motif importé, visible aperçu et PDF.');
  }

  Future<void> _enregistrerModele() async {
    final nom = TextEditingController(
      text:
          _modeleNom.isEmpty
              ? '${_nomTemplate(_template)} ${_usageActuel.$2}'
              : _modeleNom,
    );
    var defautUsage = '';
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, maj) => AlertDialog(
                  title: const Text('Enregistrer le modèle'),
                  content: SizedBox(
                    width: 460,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Le modèle garde le template, les textes, les '
                          'couleurs, le logo et les signatures. Il reste '
                          'modifiable ensuite.',
                          style: TextStyle(color: BureauCouleurs.attenue),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: nom,
                          decoration: const InputDecoration(
                            labelText: 'Nom du modèle',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: defautUsage,
                          decoration: const InputDecoration(
                            labelText: 'Définir comme modèle par défaut pour',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text(
                                'Aucun usage, garder les défauts actuels',
                              ),
                            ),
                            for (final u in usagesCertificatsBureau)
                              DropdownMenuItem(value: u.$1, child: Text(u.$2)),
                          ],
                          onChanged: (v) => maj(() => defautUsage = v ?? ''),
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
    if (ok != true || nom.text.trim().isEmpty) return;
    final champs = <String, dynamic>{
      'nom': nom.text.trim(),
      'usage': _usage,
      'template': _template,
      if (defautUsage.isNotEmpty) 'defaut_usage': defautUsage,
      'configuration': _configuration(),
    };
    try {
      final api = widget.etat.api;
      final enregistre =
          _modeleId == null
              ? await api.creerModeleCertificat(champs)
              : await api.modifierModeleCertificat(_modeleId!, champs);
      setState(() {
        _modeleId = '${enregistre['id'] ?? _modeleId ?? ''}';
        _modeleNom = nom.text.trim();
        if (defautUsage.isNotEmpty) _defautsUsage[defautUsage] = _template;
      });
      _modeles = await api.getModelesCertificats();
      if (mounted) setState(() {});
      _message('Modèle enregistré.');
    } catch (e) {
      _message('Enregistrement refusé, travail gardé à l’écran. $e');
    }
  }

  List<String> get _promotions {
    final valeurs =
        <String>{
            for (final m in _membres) ...[
              if (m.departement.trim().isNotEmpty) m.departement.trim(),
              if (m.cellule.trim().isNotEmpty) m.cellule.trim(),
              if (m.fonction.trim().isNotEmpty) m.fonction.trim(),
            ],
          }.toList()
          ..sort();
    return valeurs;
  }

  List<BureauMembre> _membresPromotion(String promotion) =>
      _membres
          .where(
            (m) =>
                m.departement.trim() == promotion ||
                m.cellule.trim() == promotion ||
                m.fonction.trim() == promotion,
          )
          .toList();

  void _ajouterBeneficiaires(List<_BeneficiaireCertificat> ajouts) {
    var ajoutes = 0;
    setState(() {
      for (final b in ajouts) {
        final existe = _beneficiaires.any(
          (e) =>
              (b.memberId != null && e.memberId == b.memberId) ||
              normaliserRecherche(e.nom) == normaliserRecherche(b.nom),
        );
        if (!existe) {
          _beneficiaires.add(b);
          ajoutes++;
        }
      }
    });
    _message(
      ajoutes == 0
          ? 'Déjà dans la liste à générer.'
          : '$ajoutes certificat${ajoutes > 1 ? 's' : ''} ajouté'
              '${ajoutes > 1 ? 's' : ''} à la liste.',
    );
  }

  Widget _generation() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: _panneau(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Qui reçoit le certificat',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  'Usage actuel : ${_usageActuel.$2}. '
                  'Template : ${_nomTemplate(_template)}.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: BureauCouleurs.attenue,
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      icon: Icon(Icons.person_rounded, size: 16),
                      label: Text('Compte membre'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: Icon(Icons.groups_rounded, size: 16),
                      label: Text('Promotion, lot'),
                    ),
                    ButtonSegment(
                      value: 2,
                      icon: Icon(Icons.person_add_rounded, size: 16),
                      label: Text('Ajout manuel'),
                    ),
                  ],
                  selected: {_sourceGeneration},
                  onSelectionChanged:
                      (v) => setState(() => _sourceGeneration = v.first),
                ),
                const SizedBox(height: 14),
                switch (_sourceGeneration) {
                  0 => _sourceCompte(),
                  1 => _sourcePromotion(),
                  _ => _sourceManuel(),
                },
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(width: 360, child: _listeGeneration()),
      ],
    );
  }

  Widget _ligneMembre(
    BureauMembre m,
    bool coche,
    void Function(bool) maj, {
    String detail = '',
  }) {
    final initiales =
        m.nom
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((p) => p[0].toUpperCase())
            .join();
    return Material(
      color: coche ? BureauCouleurs.bleuDoux : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => maj(!coche),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: coche ? BureauCouleurs.bleu : BureauCouleurs.bordure,
            ),
          ),
          child: Row(
            children: [
              Checkbox(value: coche, onChanged: (v) => maj(v ?? false)),
              CircleAvatar(
                radius: 17,
                backgroundColor: BureauCouleurs.bleuDoux,
                child: Text(
                  initiales,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: BureauCouleurs.bleuFonce,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      detail.isEmpty
                          ? [
                            if (m.matricule.isNotEmpty) m.matricule,
                            if (m.departement.isNotEmpty) m.departement,
                            if (m.cellule.isNotEmpty) m.cellule,
                          ].join(' · ')
                          : detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceCompte() {
    final recherche = normaliserRecherche(_rechercheMembre.text);
    final visibles =
        _membres.where((m) {
          if (recherche.isEmpty) return true;
          return normaliserRecherche(
            '${m.nom} ${m.matricule} ${m.departement} ${m.cellule}',
          ).contains(recherche);
        }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 38,
          child: TextField(
            controller: _rechercheMembre,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Rechercher un membre',
              prefixIcon: Icon(Icons.search_rounded, size: 17),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_membres.isEmpty)
          const Text(
            'Aucun compte membre chargé. Ajout manuel possible, '
            'aucun compte créé.',
            style: TextStyle(color: BureauCouleurs.attenue),
          )
        else
          SizedBox(
            height: 360,
            child: ListView.separated(
              itemCount: visibles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final m = visibles[i];
                return _ligneMembre(
                  m,
                  _membresCoches.contains(m.id),
                  (v) => setState(() {
                    v ? _membresCoches.add(m.id) : _membresCoches.remove(m.id);
                  }),
                );
              },
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed:
              _membresCoches.isEmpty
                  ? null
                  : () {
                    _ajouterBeneficiaires([
                      for (final m in _membres)
                        if (_membresCoches.contains(m.id))
                          _BeneficiaireCertificat(
                            nom: m.nom,
                            memberId: m.id,
                            matricule: m.matricule,
                            source: 'compte',
                            promotion:
                                m.departement.isNotEmpty
                                    ? m.departement
                                    : m.cellule,
                          ),
                    ]);
                    setState(() => _membresCoches.clear());
                  },
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text(
            'Ajouter à la liste'
            '${_membresCoches.isEmpty ? '' : ' (${_membresCoches.length})'}',
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Les informations viennent des comptes membres. Nom, '
          'matricule et promotion se remplissent seuls.',
          style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
        ),
      ],
    );
  }

  Widget _sourcePromotion() {
    final promotions = _promotions;
    final choisie =
        _promotionChoisie != null && promotions.contains(_promotionChoisie)
            ? _promotionChoisie
            : promotions.firstOrNull;
    final membres =
        choisie == null ? const <BureauMembre>[] : _membresPromotion(choisie);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: choisie,
          decoration: const InputDecoration(
            labelText: 'Promotion',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: [
            for (final p in promotions)
              DropdownMenuItem(value: p, child: Text(p)),
          ],
          onChanged:
              (v) => setState(() {
                _promotionChoisie = v;
                _promotionCoches.clear();
              }),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton(
              onPressed:
                  membres.isEmpty
                      ? null
                      : () => setState(
                        () => _promotionCoches.addAll(membres.map((m) => m.id)),
                      ),
              child: const Text('Tout cocher'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed:
                  _promotionCoches.isEmpty
                      ? null
                      : () => setState(() => _promotionCoches.clear()),
              child: const Text('Tout décocher'),
            ),
            const Spacer(),
            Text(
              '${_promotionCoches.length} sélectionné'
              '${_promotionCoches.length > 1 ? 's' : ''}',
              style: const TextStyle(
                fontSize: 12.5,
                color: BureauCouleurs.attenue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (promotions.isEmpty)
          const Text(
            'Aucune promotion dans les comptes membres chargés. '
            'Département, cellule ou fonction donne le lot.',
            style: TextStyle(color: BureauCouleurs.attenue),
          )
        else
          SizedBox(
            height: 330,
            child: ListView.separated(
              itemCount: membres.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final m = membres[i];
                return _ligneMembre(
                  m,
                  _promotionCoches.contains(m.id),
                  (v) => setState(() {
                    v
                        ? _promotionCoches.add(m.id)
                        : _promotionCoches.remove(m.id);
                  }),
                  detail: [
                    if (m.matricule.isNotEmpty) m.matricule,
                    choisie ?? '',
                  ].join(' · '),
                );
              },
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed:
              _promotionCoches.isEmpty || choisie == null
                  ? null
                  : () {
                    _ajouterBeneficiaires([
                      for (final m in membres)
                        if (_promotionCoches.contains(m.id))
                          _BeneficiaireCertificat(
                            nom: m.nom,
                            memberId: m.id,
                            matricule: m.matricule,
                            source: 'promotion',
                            promotion: choisie,
                          ),
                    ]);
                    setState(() => _promotionCoches.clear());
                  },
          icon: const Icon(Icons.groups_rounded, size: 17),
          label: const Text('Ajouter le lot à la liste'),
        ),
      ],
    );
  }

  Widget _sourceManuel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _champ(_manuelPrenom, 'Prénom')),
            const SizedBox(width: 10),
            Expanded(child: _champ(_manuelNom, 'Nom')),
          ],
        ),
        _champ(
          _manuelComplement,
          'Information complémentaire',
          aide: 'Exemple conjoint, mention, classe',
        ),
        _champ(_manuelDate, 'Date de l’événement', aide: 'AAAA-MM-JJ'),
        FilledButton.icon(
          onPressed: () {
            final nom =
                '${_manuelPrenom.text.trim()} ${_manuelNom.text.trim()}'.trim();
            if (nom.isEmpty) {
              _message('Nom requis pour l’ajout manuel.');
              return;
            }
            _ajouterBeneficiaires([
              _BeneficiaireCertificat(
                nom: nom,
                source: 'manuel',
                complement: _manuelComplement.text.trim(),
                dateEvenement: _manuelDate.text.trim(),
              ),
            ]);
            _manuelPrenom.clear();
            _manuelNom.clear();
            _manuelComplement.clear();
            _manuelDate.clear();
            setState(() {});
          },
          icon: const Icon(Icons.person_add_rounded, size: 17),
          label: const Text('Ajouter à la liste'),
        ),
        const SizedBox(height: 8),
        const Text(
          'Pour une personne sans compte. Mariage, visiteur, '
          'enfant ou invité. Aucun compte créé.',
          style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
        ),
      ],
    );
  }

  Widget _listeGeneration() {
    return _panneau(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Liste à générer',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${_beneficiaires.length} certificat'
                '${_beneficiaires.length > 1 ? 's' : ''}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: BureauCouleurs.attenue,
                ),
              ),
              TextButton(
                onPressed:
                    _beneficiaires.isEmpty
                        ? null
                        : () => setState(() => _beneficiaires.clear()),
                child: const Text('Vider'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_beneficiaires.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Text(
                    'Liste vide pour le moment',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Choisissez un compte, une promotion entière, '
                    'ou ajoutez une personne manuellement.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _beneficiaires.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final b = _beneficiaires[i];
                  return Material(
                    color: Colors.transparent,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        b.nom,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          switch (b.source) {
                            'compte' => 'Compte membre',
                            'promotion' => 'Promotion',
                            _ => 'Manuel',
                          },
                          if (b.promotion.isNotEmpty) b.promotion,
                          if (b.matricule.isNotEmpty) b.matricule,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Retirer',
                        onPressed:
                            () => setState(() => _beneficiaires.removeAt(i)),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _apercuPdf,
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
            label: const Text('Aperçu PDF'),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed:
                _beneficiaires.isEmpty || _generationEnCours ? null : _generer,
            icon:
                _generationEnCours
                    ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.badge_rounded, size: 17),
            label: const Text('Générer et inscrire au registre'),
          ),
          const SizedBox(height: 10),
          const Text(
            'Chaque certificat reçoit un numéro unique et un QR de '
            'vérification. Le lot complet part en un seul PDF A4 paysage.',
            style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
          ),
        ],
      ),
    );
  }

  Future<void> _apercuPdf() async {
    final b = _beneficiaires.firstOrNull;
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Aperçu PDF'),
            content: SizedBox(
              width: 760,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _apercu(b: b),
                  const SizedBox(height: 10),
                  Text(
                    _beneficiaires.isEmpty
                        ? 'Aperçu du modèle, aucun bénéficiaire choisi.'
                        : '${_beneficiaires.length} page'
                            '${_beneficiaires.length > 1 ? 's' : ''} A4 paysage, '
                            'numéros attribués à la génération.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _choisirSortiePdf(
                    'certificats-apercu',
                    pdfCertificatsA4Paysage([
                      if (_beneficiaires.isEmpty)
                        _pagePdf(null)
                      else
                        for (final e in _beneficiaires) _pagePdf(e),
                    ]),
                  );
                },
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Télécharger le PDF'),
              ),
            ],
          ),
    );
  }

  Future<void> _generer() async {
    if (_generationEnCours) return;
    _cleIdempotenceGeneration ??=
        'cert-${DateTime.now().microsecondsSinceEpoch}-${_beneficiaires.length}-${_usage.hashCode.abs()}';
    setState(() => _generationEnCours = true);
    try {
      final emis = await widget.etat.api.genererCertificats({
        'usage': _usage,
        'template': _template,
        if (_modeleId != null) 'modele_id': _modeleId,
        'configuration': _configuration(),
        'beneficiaires': [for (final b in _beneficiaires) b.toJson()],
        'cle_idempotence': _cleIdempotenceGeneration,
      });
      if (emis.isEmpty) {
        throw const ApiException(
          'Génération sans numéro retourné, liste gardée.',
        );
      }
      final pages = <CertificatPagePdf>[];
      for (var i = 0; i < emis.length; i++) {
        final ligne = emis[i];
        final b = i < _beneficiaires.length ? _beneficiaires[i] : null;
        pages.add(
          _pagePdf(
            b,
            numero: '${ligne['numero'] ?? ''}',
            jetonVerification:
                '${ligne['jeton_verification'] ?? ''}'.isEmpty
                    ? null
                    : '${ligne['jeton_verification']}',
          ),
        );
      }
      final nombre = emis.length;
      if (!mounted) return;
      setState(() {
        _beneficiaires.clear();
        _cleIdempotenceGeneration = null;
        _generationEnCours = false;
      });
      _registre = await widget.etat.api.getCertificatsRegistre();
      if (mounted) setState(() {});
      _message('$nombre certificat${nombre > 1 ? 's' : ''} au registre.');
      await _choisirSortiePdf(
        'certificats-$_usage',
        pdfCertificatsA4Paysage(pages),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _generationEnCours = false);
      _message('Génération refusée, liste gardée. $e');
    }
  }

  /// Impression dialogue système existant, enregistrement repli.
  Future<void> _choisirSortiePdf(String nom, Uint8List octets) async {
    if (!mounted) return;
    final choix = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(nom),
            content: const Text(
              'PDF A4 paysage prêt. Imprimer directement ou '
              'enregistrer le PDF.',
            ),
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
      try {
        final ok = await imprimerPdfDirect(nom: nom, octets: octets);
        _message(
          ok
              ? 'Impression envoyée à l’imprimante.'
              : 'Impression annulée, PDF toujours enregistrable.',
        );
      } catch (_) {
        _message(
          'Impression impossible sur cet ordinateur. Enregistrez le PDF.',
        );
      }
    } else {
      try {
        final chemin = await FilePicker.platform.saveFile(
          dialogTitle: nom,
          fileName: '$nom.pdf',
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
          bytes: octets,
        );
        if (chemin != null) _message('PDF enregistré, prêt à imprimer.');
      } catch (e) {
        _message('Enregistrement refusé. $e');
      }
    }
  }

  String _libelleUsage(String id) =>
      usagesCertificatsBureau
          .where((u) => u.$1 == id)
          .map((u) => u.$2)
          .firstOrNull ??
      id;

  String _libelleStatut(String statut) => switch (statut) {
    'genere' => 'Généré',
    'imprime' => 'Imprimé',
    'remis' => 'Remis',
    'archive' => 'Archivé',
    'revoque' => 'Révoqué',
    _ => statut,
  };

  Widget _registrePage() {
    final recherche = normaliserRecherche(_rechercheRegistre.text);
    final visibles =
        _registre.where((e) {
          if (_filtreRegistreUsage.isNotEmpty &&
              e['usage'] != _filtreRegistreUsage) {
            return false;
          }
          if (recherche.isEmpty) return true;
          return normaliserRecherche(
            '${e['numero']} ${e['beneficiaire_nom'] ?? e['nom']} '
            '${e['promotion']}',
          ).contains(recherche);
        }).toList();
    int compte(String statut) =>
        _registre.where((e) => e['statut'] == statut).length;
    final attente = compte('genere') + compte('imprime');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _chiffre('${_registre.length}', 'Certificats générés'),
            const SizedBox(width: 10),
            _chiffre('$attente', 'En attente de remise'),
            const SizedBox(width: 10),
            _chiffre('${compte('remis')}', 'Déjà remis'),
            const SizedBox(width: 10),
            _chiffre(
              _registre.isEmpty ? '0 %' : '100 %',
              'Avec QR de vérification',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            ChoiceChip(
              label: const Text('Tous', style: TextStyle(fontSize: 12.5)),
              selected: _filtreRegistreUsage.isEmpty,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() => _filtreRegistreUsage = ''),
            ),
            for (final u in usagesCertificatsBureau)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(
                  label: Text(u.$2, style: const TextStyle(fontSize: 12.5)),
                  selected: _filtreRegistreUsage == u.$1,
                  visualDensity: VisualDensity.compact,
                  onSelected:
                      (_) => setState(() => _filtreRegistreUsage = u.$1),
                ),
              ),
            const Spacer(),
            SizedBox(
              width: 230,
              height: 36,
              child: TextField(
                controller: _rechercheRegistre,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Rechercher au registre',
                  prefixIcon: Icon(Icons.search_rounded, size: 17),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _panneau(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  color: BureauCouleurs.fondDoux,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                ),
                child: const Row(
                  children: [
                    Expanded(flex: 3, child: Text('Numéro', style: _entete)),
                    Expanded(
                      flex: 5,
                      child: Text('Bénéficiaire', style: _entete),
                    ),
                    Expanded(flex: 2, child: Text('Usage', style: _entete)),
                    Expanded(flex: 2, child: Text('Source', style: _entete)),
                    Expanded(flex: 3, child: Text('Date', style: _entete)),
                    SizedBox(width: 44, child: Text('QR', style: _entete)),
                    Expanded(flex: 2, child: Text('Statut', style: _entete)),
                    SizedBox(width: 48, child: Text('Actions', style: _entete)),
                  ],
                ),
              ),
              if (visibles.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'Aucun certificat au registre pour ce filtre.',
                    style: TextStyle(color: BureauCouleurs.attenue),
                  ),
                )
              else
                for (final e in visibles) _ligneRegistre(e),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panneau(
          child: Row(
            children: [
              const Icon(
                Icons.qr_code_2_rounded,
                color: BureauCouleurs.bleuFonce,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Le QR renvoie au numéro du registre. Un certificat '
                  'retrouvé se vérifie en quelques secondes, sans compte.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              SizedBox(
                width: 240,
                height: 38,
                child: TextField(
                  controller: _verification,
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'Numéro à vérifier',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _verifierNumero(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _verifierNumero,
                child: const Text('Vérifier'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _entete = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w800,
    color: BureauCouleurs.attenue,
  );

  Widget _ligneRegistre(Map<String, dynamic> e) {
    final numero = '${e['numero'] ?? ''}';
    final statut = '${e['statut'] ?? 'genere'}';
    final date = '${e['date'] ?? e['created_at'] ?? ''}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: BureauCouleurs.bordure)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              numero,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${e['beneficiaire_nom'] ?? e['nom'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  [
                    _nomTemplate('${e['template'] ?? ''}'),
                    if ('${e['promotion'] ?? ''}'.isNotEmpty)
                      '${e['promotion']}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: BureauCouleurs.attenue,
                  ),
                ),
              ],
            ),
          ),
          Expanded(flex: 2, child: Text(_libelleUsage('${e['usage'] ?? ''}'))),
          Expanded(
            flex: 2,
            child: Text(switch ('${e['source'] ?? 'manuel'}') {
              'compte' => 'Compte',
              'promotion' => 'Promotion',
              _ => 'Manuel',
            }),
          ),
          Expanded(
            flex: 3,
            child: Text(
              date.length >= 10 ? _dateFr(date.substring(0, 10)) : date,
            ),
          ),
          SizedBox(
            width: 44,
            child: QrImageView(
              data: payloadVerificationCertificat(
                widget.etat.api.baseUrl,
                '${e['jeton_verification'] ?? numero}',
              ),
              size: 34,
              padding: EdgeInsets.zero,
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                label: Text(
                  _libelleStatut(statut),
                  style: const TextStyle(fontSize: 11.5),
                ),
                visualDensity: VisualDensity.compact,
                backgroundColor: switch (statut) {
                  'remis' => const Color(0xFFE3F4EC),
                  'revoque' => const Color(0xFFFDE8E5),
                  'archive' => BureauCouleurs.fond,
                  _ => BureauCouleurs.bleuDoux,
                },
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: PopupMenuButton<String>(
              tooltip: 'Actions',
              onSelected: (action) => _actionRegistre(e, action),
              itemBuilder:
                  (context) => [
                    const PopupMenuItem(
                      value: 'voir',
                      child: Text('Voir le certificat'),
                    ),
                    if (statut != 'remis' && statut != 'revoque')
                      const PopupMenuItem(
                        value: 'remis',
                        child: Text('Marquer remis'),
                      ),
                    if (statut != 'imprime' && statut != 'revoque')
                      const PopupMenuItem(
                        value: 'imprime',
                        child: Text('Marquer imprimé'),
                      ),
                    const PopupMenuItem(
                      value: 'pdf',
                      child: Text('Télécharger le PDF'),
                    ),
                    if (statut != 'archive')
                      const PopupMenuItem(
                        value: 'archive',
                        child: Text('Archiver'),
                      ),
                    if (statut != 'revoque')
                      const PopupMenuItem(
                        value: 'revoque',
                        child: Text('Révoquer'),
                      ),
                  ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _actionRegistre(Map<String, dynamic> e, String action) async {
    final numero = '${e['numero'] ?? ''}';
    if (action == 'voir' || action == 'pdf') {
      final contenuBrut = e['contenu'];
      final configBrut =
          e['configuration'] ??
          (contenuBrut is Map ? contenuBrut['configuration'] : null);
      final page = _pagePdf(
        _BeneficiaireCertificat(
          nom: '${e['beneficiaire_nom'] ?? e['nom'] ?? ''}',
          source: '${e['source'] ?? 'manuel'}',
          promotion: '${e['promotion'] ?? ''}',
        ),
        numero: numero,
        configRegistre:
            configBrut is Map ? Map<String, dynamic>.from(configBrut) : null,
        templateRegistre: '${e['template'] ?? _template}',
        usageRegistre: '${e['usage'] ?? _usage}',
        jetonVerification:
            '${e['jeton_verification'] ?? ''}'.isEmpty
                ? null
                : '${e['jeton_verification']}',
      );
      final octets = pdfCertificatsA4Paysage([page]);
      if (action == 'pdf') {
        await _choisirSortiePdf('certificat-$numero', octets);
        return;
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: Text('Certificat $numero'),
              content: SizedBox(
                width: 760,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _apercu(
                      template: '${e['template'] ?? _template}',
                      b: _BeneficiaireCertificat(
                        nom: '${e['beneficiaire_nom'] ?? e['nom'] ?? ''}',
                        promotion: '${e['promotion'] ?? ''}',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Statut ${_libelleStatut('${e['statut'] ?? 'genere'}')}. '
                      'QR ${payloadVerificationCertificat(widget.etat.api.baseUrl, '${e['jeton_verification'] ?? numero}')}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fermer'),
                ),
                if (e['statut'] != 'remis' && e['statut'] != 'revoque')
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _actionRegistre(e, 'remis');
                    },
                    child: const Text('Marquer remis'),
                  ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _choisirSortiePdf('certificat-$numero', octets);
                  },
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Télécharger le PDF'),
                ),
              ],
            ),
      );
      return;
    }
    if (action == 'revoque') {
      final ok = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Révoquer le certificat'),
              content: Text(
                'Révoquer $numero ? La vérification montrera ce statut.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Révoquer'),
                ),
              ],
            ),
      );
      if (ok != true) return;
    }
    try {
      final maj = await widget.etat.api.modifierCertificatRegistre(
        '${e['id']}',
        statut: action,
      );
      setState(() {
        _registre = [
          for (final ligne in _registre)
            if (ligne['id'] == e['id'])
              {...ligne, ...maj, 'statut': action}
            else
              ligne,
        ];
      });
      _message('$numero, statut ${_libelleStatut(action)}.');
    } catch (err) {
      _message('Statut refusé par l’API. $err');
    }
  }

  Future<void> _verifierNumero() async {
    final numero = _verification.text.trim().toUpperCase();
    if (numero.isEmpty) {
      _message('Numéro requis pour vérifier.');
      return;
    }
    final trouve =
        _registre
            .where((e) => '${e['numero']}'.toUpperCase() == numero)
            .firstOrNull;
    final payload = payloadVerificationCertificat(
      widget.etat.api.baseUrl,
      '${trouve?['jeton_verification'] ?? numero}',
    );
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('Vérification $numero'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  QrImageView(data: payload, size: 150),
                  const SizedBox(height: 12),
                  Text(
                    trouve == null
                        ? 'Numéro absent du registre chargé. '
                            'Vérification publique par le QR.'
                        : '${trouve['beneficiaire_nom'] ?? trouve['nom']} · '
                            '${_libelleUsage('${trouve['usage'] ?? ''}')} · '
                            '${_libelleStatut('${trouve['statut'] ?? ''}')}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    payload,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }
}

class _ZoneSurePainter extends CustomPainter {
  const _ZoneSurePainter(this.couleur);
  final Color couleur;
  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = couleur.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
    const dash = 6.0;
    for (var x = 0.0; x < size.width; x += dash * 2) {
      canvas.drawLine(
        Offset(x, 0),
        Offset((x + dash).clamp(0, size.width).toDouble(), 0),
        paint,
      );
      canvas.drawLine(
        Offset(x, size.height),
        Offset((x + dash).clamp(0, size.width).toDouble(), size.height),
        paint,
      );
    }
    for (var y = 0.0; y < size.height; y += dash * 2) {
      canvas.drawLine(
        Offset(0, y),
        Offset(0, (y + dash).clamp(0, size.height).toDouble()),
        paint,
      );
      canvas.drawLine(
        Offset(size.width, y),
        Offset(size.width, (y + dash).clamp(0, size.height).toDouble()),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ZoneSurePainter ancien) => ancien.couleur != couleur;
}

/// Décor templates et motifs, aperçu écran.
class _DecorCertificatPainter extends CustomPainter {
  const _DecorCertificatPainter(
    this.template,
    this.couleur, {
    this.fond = Colors.white,
    this.accent = const Color(0xFF1463D8),
    this.motif = 'aucun',
    this.motifOpacite = 0.16,
    this.motifTaille = 1,
    this.motifPosition = Offset.zero,
  });
  final String template;
  final Color couleur;
  final Color fond;
  final Color accent;
  final String motif;
  final double motifOpacite;
  final double motifTaille;
  final Offset motifPosition;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 842;
    final trait =
        Paint()
          ..color = couleur
          ..style = PaintingStyle.stroke;
    final plein = Paint()..color = couleur;
    final clair =
        Paint()
          ..color = couleur.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke;
    Rect cadre(double marge) => Rect.fromLTRB(
      marge * s,
      marge * s,
      size.width - marge * s,
      size.height - marge * s,
    );
    if (motif != 'aucun' && motif != 'personnel') {
      final mp =
          Paint()
            ..color = accent.withValues(
              alpha: motifOpacite.clamp(0, 1).toDouble(),
            );
      final ms =
          mp
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2;
      final pas = 54 * s / motifTaille.clamp(0.3, 3).toDouble();
      final dx = motifPosition.dx * s;
      final dy = -motifPosition.dy * s;
      if (motif == 'points') {
        for (var x = pas / 2; x < size.width; x += pas) {
          for (var y = pas / 2; y < size.height; y += pas) {
            canvas.drawCircle(Offset(x + dx, y + dy), 3 * s, mp);
          }
        }
      } else if (motif == 'lignes') {
        for (var x = -size.height; x < size.width + size.height; x += pas) {
          canvas.drawLine(
            Offset(x + dx, dy),
            Offset(x + size.height + dx, size.height + dy),
            ms,
          );
        }
      } else if (motif == 'cercles') {
        for (var rayon = pas; rayon < 620 * s; rayon += pas) {
          canvas.drawCircle(
            Offset(size.width / 2 + dx, size.height / 2 + dy),
            rayon,
            ms,
          );
        }
      } else if (motif == 'feuilles') {
        for (var x = pas; x < size.width; x += pas * 1.6) {
          for (var y = pas; y < size.height; y += pas * 1.6) {
            canvas.drawCircle(Offset(x + dx, y + dy), 10 * s, mp);
            canvas.drawCircle(
              Offset(x + 14 * s + dx, y - 10 * s + dy),
              7 * s,
              mp,
            );
          }
        }
      } else if (motif == 'croix') {
        ms.strokeWidth = 2;
        for (var x = pas; x < size.width; x += pas * 1.8) {
          for (var y = pas; y < size.height; y += pas * 1.8) {
            canvas.drawLine(
              Offset(x + dx, y - 18 * s + dy),
              Offset(x + dx, y + 14 * s + dy),
              ms,
            );
            canvas.drawLine(
              Offset(x - 10 * s + dx, y - 6 * s + dy),
              Offset(x + 10 * s + dx, y - 6 * s + dy),
              ms,
            );
          }
        }
      }
    }
    switch (template) {
      case 'vague':
        trait.strokeWidth = 1.2;
        canvas.drawRect(cadre(26), trait);
        final vague =
            Path()
              ..moveTo(0, size.height)
              ..lineTo(0, size.height - 74 * s)
              ..cubicTo(
                180 * s,
                size.height - 118 * s,
                300 * s,
                size.height - 26 * s,
                470 * s,
                size.height - 58 * s,
              )
              ..cubicTo(
                640 * s,
                size.height - 90 * s,
                720 * s,
                size.height - 44 * s,
                size.width,
                size.height - 84 * s,
              )
              ..lineTo(size.width, size.height)
              ..close();
        canvas.drawPath(vague, plein);
      case 'minimal':
        // Filets hors texte, entre logo et église en haut,
        // sous numéro et Vérifier en bas, aucun texte rayé.
        trait.strokeWidth = 1;
        canvas.drawLine(
          Offset(110 * s, 72 * s),
          Offset(size.width - 110 * s, 72 * s),
          trait,
        );
        canvas.drawLine(
          Offset(110 * s, size.height - 54 * s),
          Offset(size.width - 110 * s, size.height - 54 * s),
          trait,
        );
      case 'arche':
        trait.strokeWidth = 1.8;
        final arche =
            Path()
              ..moveTo(86 * s, size.height - 54 * s)
              ..lineTo(86 * s, 235 * s)
              ..cubicTo(86 * s, 95 * s, 240 * s, 47 * s, size.width / 2, 47 * s)
              ..cubicTo(602 * s, 47 * s, 756 * s, 95 * s, 756 * s, 235 * s)
              ..lineTo(756 * s, size.height - 54 * s);
        canvas.drawPath(arche, trait);
      case 'geometrique':
        canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..lineTo(250 * s, 0)
            ..lineTo(0, 165 * s)
            ..close(),
          plein,
        );
        canvas.drawPath(
          Path()
            ..moveTo(size.width, size.height)
            ..lineTo(size.width - 250 * s, size.height)
            ..lineTo(size.width, size.height - 165 * s)
            ..close(),
          plein,
        );
        trait.strokeWidth = 1;
        canvas.drawRect(cadre(34), trait);
      case 'sceau_central':
        clair.strokeWidth = 2;
        canvas.drawCircle(
          Offset(size.width / 2, size.height / 2),
          168 * s,
          clair,
        );
        canvas.drawCircle(
          Offset(size.width / 2, size.height / 2),
          146 * s,
          clair,
        );
        trait.strokeWidth = 1.2;
        canvas.drawRect(cadre(28), trait);
      case 'lignes':
        trait.strokeWidth = 0.7;
        for (var i = 0; i < 4; i++) {
          canvas.drawRect(cadre(30 + i * 7), trait);
        }
      case 'cercles':
        clair.strokeWidth = 1.6;
        for (final rayon in const [70.0, 112.0, 154.0]) {
          canvas.drawCircle(Offset(66 * s, 40 * s), rayon * s, clair);
          canvas.drawCircle(
            Offset(size.width - 66 * s, size.height - 40 * s),
            rayon * s,
            clair,
          );
        }
        trait.strokeWidth = 1;
        canvas.drawRect(cadre(28), trait);
      case 'bande':
        canvas.drawRect(Rect.fromLTWH(0, 0, 118 * s, size.height), plein);
        trait.strokeWidth = 1;
        canvas.drawRect(
          Rect.fromLTRB(
            140 * s,
            28 * s,
            size.width - 28 * s,
            size.height - 28 * s,
          ),
          trait,
        );
      case 'cadre_epais':
        trait.strokeWidth = 13 * s + 2;
        canvas.drawRect(cadre(20), trait);
        trait.strokeWidth = 0.8;
        canvas.drawRect(cadre(42), trait);
      case 'laurier':
        trait.strokeWidth = 1.2;
        canvas.drawRect(cadre(30), trait);
        for (var i = 0; i < 9; i++) {
          final y = size.height - (92 + i * 13) * s;
          canvas.drawCircle(Offset(126 * s + i * 7 * s, y), 6 * s + 1, plein);
          canvas.drawCircle(
            Offset(size.width - 126 * s - i * 7 * s, y),
            6 * s + 1,
            plein,
          );
        }
      case 'horizon':
        canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 104 * s), plein);
        canvas.drawCircle(
          Offset(size.width / 2, 104 * s),
          44 * s,
          Paint()..color = fond,
        );
        trait.strokeWidth = 1.4;
        canvas.drawCircle(Offset(size.width / 2, 104 * s), 44 * s, trait);
      default:
        trait.strokeWidth = 2.2;
        canvas.drawRect(cadre(28), trait);
        trait.strokeWidth = 0.8;
        canvas.drawRect(cadre(40), trait);
        for (final coin in [
          Offset(28 * s, 28 * s),
          Offset(28 * s, size.height - 28 * s),
          Offset(size.width - 28 * s, 28 * s),
          Offset(size.width - 28 * s, size.height - 28 * s),
        ]) {
          canvas.drawCircle(coin, 8 * s + 1, plein);
        }
    }
  }

  @override
  bool shouldRepaint(_DecorCertificatPainter ancien) =>
      ancien.template != template ||
      ancien.couleur != couleur ||
      ancien.fond != fond ||
      ancien.accent != accent ||
      ancien.motif != motif ||
      ancien.motifOpacite != motifOpacite ||
      ancien.motifTaille != motifTaille ||
      ancien.motifPosition != motifPosition;
}
