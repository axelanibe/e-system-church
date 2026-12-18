import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/paypal_card_fields.dart';
import '../state/app_state.dart';
import 'carte_paiement_visuel.dart';
import 'pack_espace_selection.dart';

/// Création commande serveur. Total déjà figé avant la feuille,
/// aucun montant envoyé par le client.
typedef CreerCommandePaypal =
    Future<Map<String, dynamic>> Function({
      required bool enregistrerCarte,
      String? carteId,
    });

/// Capture serveur après approbation ou carte enregistrée.
typedef CapturerCommandePaypal =
    Future<Map<String, dynamic>> Function(String orderId);

/// Erreur paiement propre. Jamais identifiant, code, statut
/// technique ni message brut du prestataire.
String messageErreurPaiementPropre(Object error, {bool ajoutCarte = false}) {
  final brut = error.toString().trim();
  const exacts = {
    'Paiement refusé. Vérifiez la carte et réessayez.',
    'Paiement indisponible pour le moment. Réessayez.',
    'Paiement impossible pour le moment. Réessayez.',
    'Carte non enregistrée. Vérifiez la carte et réessayez.',
    'Nom sur la carte requis.',
    'Carte non enregistrée. Réessayez.',
    'Nouvelle carte indisponible pour le moment.',
    'Nouvelle carte indisponible pour le moment. Réessayez.',
    'Prix à configurer par la plateforme.',
    'Taux du jour indisponible, aucun taux inventé.',
    'Total à recalculer. Fermez puis rouvrez le paiement.',
    'Choisissez enregistrer ou une carte existante.',
    'Carte introuvable pour votre compte.',
    'Délai dépassé. Recommencez l’enregistrement de la carte.',
    'Paiement non confirmé, aucun abonnement activé.',
    'Paiement non confirmé, aucun pack activé.',
  };
  if (exacts.contains(brut)) return brut;
  final bas = brut.toLowerCase();
  if (bas.contains('nom sur la carte requis')) {
    return 'Nom sur la carte requis.';
  }
  if (bas.contains('load failed') ||
      bas.contains('socketexception') ||
      bas.contains('failed host lookup') ||
      bas.contains('network is unreachable') ||
      bas.contains('connection refused') ||
      bas.contains('clientexception')) {
    return 'Pas de connexion internet. Vérifiez votre connexion et réessayez.';
  }
  if (bas.contains('prix à configurer')) {
    return 'Prix à configurer par la plateforme.';
  }
  if (bas.contains('taux du jour indisponible')) {
    return 'Taux du jour indisponible, aucun taux inventé.';
  }
  if (bas.contains('total à recalculer')) {
    return 'Total à recalculer. Fermez puis rouvrez le paiement.';
  }
  if (bas.contains('délai dépassé') || bas.contains('expiré')) {
    return ajoutCarte
        ? 'Délai dépassé. Recommencez l’enregistrement de la carte.'
        : 'Paiement refusé. Vérifiez la carte et réessayez.';
  }
  if (bas.contains('refus') ||
      bas.contains('declin') ||
      bas.contains('invalid') ||
      bas.contains('invalide') ||
      bas.contains('incorrect')) {
    return ajoutCarte
        ? 'Carte non enregistrée. Vérifiez la carte et réessayez.'
        : 'Paiement refusé. Vérifiez la carte et réessayez.';
  }
  if (bas.contains('indisponible') ||
      bas.contains('non configur') ||
      bas.contains('unavailable')) {
    return ajoutCarte
        ? 'Nouvelle carte indisponible pour le moment.'
        : 'Paiement indisponible pour le moment. Réessayez.';
  }
  return ajoutCarte
      ? 'Carte non enregistrée. Réessayez.'
      : 'Paiement impossible pour le moment. Réessayez.';
}

/// Feuille Paiement maquette. Total figé, carte enregistrée
/// ou Autre carte, champs hébergés PayPal sur le web.
/// Hors web, cadres désactivés, carte enregistrée payable.
/// Retourne la capture serveur, null si fermée sans payer.
Future<Map<String, dynamic>?> montrerPaiementPaypalSheet(
  BuildContext context, {
  required String totalLibelle,
  String? totalSecondaireLibelle,
  required String monnaie,
  required String mentionBas,
  required CreerCommandePaypal creerCommande,
  required CapturerCommandePaypal capturerCommande,
  PaypalCardFieldsController? champsTest,
  List<({String libelle, String valeur})> lignesRecap = const [],
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder:
        (_) => _PaiementPaypalSheet(
          totalLibelle: totalLibelle,
          totalSecondaireLibelle: totalSecondaireLibelle,
          monnaie: monnaie,
          mentionBas: mentionBas,
          creerCommande: creerCommande,
          capturerCommande: capturerCommande,
          champsTest: champsTest,
          lignesRecap: lignesRecap,
        ),
  );
}

/// Ajout carte Paramètres, vault seulement, aucun achat.
/// Retourne vrai si la carte est enregistrée serveur.
Future<bool> montrerAjoutCartePaypalSheet(
  BuildContext context, {
  PaypalCardFieldsController? champsTest,
}) async {
  final resultat = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PaiementPaypalSheet.ajoutCarte(champsTest: champsTest),
  );
  return resultat != null;
}

class _PaiementPaypalSheet extends StatefulWidget {
  final String? totalLibelle;
  final String? totalSecondaireLibelle;
  final String? monnaie;
  final String? mentionBas;
  final CreerCommandePaypal? creerCommande;
  final CapturerCommandePaypal? capturerCommande;
  final bool ajoutCarte;
  final PaypalCardFieldsController? champsTest;
  final List<({String libelle, String valeur})> lignesRecap;

  const _PaiementPaypalSheet({
    required this.totalLibelle,
    this.totalSecondaireLibelle,
    required this.monnaie,
    required this.mentionBas,
    required this.creerCommande,
    required this.capturerCommande,
    this.champsTest,
    this.lignesRecap = const [],
  }) : ajoutCarte = false;

  const _PaiementPaypalSheet.ajoutCarte({this.champsTest})
    : totalLibelle = null,
      totalSecondaireLibelle = null,
      monnaie = null,
      mentionBas = null,
      creerCommande = null,
      capturerCommande = null,
      lignesRecap = const [],
      ajoutCarte = true;

  @override
  State<_PaiementPaypalSheet> createState() => _PaiementPaypalSheetState();
}

class _PaiementPaypalSheetState extends State<_PaiementPaypalSheet> {
  late final PaypalCardFieldsController _champs =
      widget.champsTest ?? PaypalCardFieldsController();
  List<CartePaiementInfo> _cartes = const [];
  String? _clientId;
  String? _environnement;
  String? _userIdToken;
  String? _carteChoisieId;
  bool _autreCarte = true;
  bool _enregistrer = false;
  bool _charge = false;
  bool _sdkPret = false;
  bool _sdkEnCours = false;
  bool _enCours = false;
  String? _erreur;
  String? _messageChamps;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _champs.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final data = await context.read<AppState>().api.getCartesPaiement();
      if (!mounted) return;
      final items =
          (data['items'] as List<dynamic>? ?? const [])
              .whereType<Map>()
              .map(
                (e) =>
                    CartePaiementInfo.depuisJson(Map<String, dynamic>.from(e)),
              )
              .where((carte) => carte.id.isNotEmpty)
              .toList();
      setState(() {
        _cartes = items;
        _clientId = _texte(data, ['client_id', 'clientId']);
        _environnement = _texte(data, ['environnement', 'environment']);
        _userIdToken = _texte(data, ['user_id_token', 'userIdToken']);
        _charge = true;
        if (!widget.ajoutCarte && items.isNotEmpty) {
          _carteChoisieId = items.first.id;
          _autreCarte = false;
        } else {
          _autreCarte = true;
        }
        if (!_champs.disponible) {
          _messageChamps =
              'Nouvelle carte sur le site seulement. '
              'Aucune saisie carte ici.';
        } else if (_clientId == null) {
          _messageChamps = 'Nouvelle carte indisponible pour le moment.';
        }
      });
      if (_champs.disponible && _clientId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _preparerSdk());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _charge = true;
        _erreur = messageErreurPaiementPropre(e, ajoutCarte: widget.ajoutCarte);
        _messageChamps = 'Nouvelle carte indisponible pour le moment.';
      });
    }
  }

  String? _texte(Map<String, dynamic> data, List<String> cles) {
    for (final cle in cles) {
      final valeur = data[cle];
      if (valeur != null && '$valeur'.trim().isNotEmpty) {
        return '$valeur'.trim();
      }
    }
    return null;
  }

  Future<void> _preparerSdk() async {
    if (!mounted || _sdkPret || _sdkEnCours || _clientId == null) return;
    setState(() => _sdkEnCours = true);
    try {
      await _champs.preparer(
        clientId: _clientId!,
        environnement: _environnement,
        userIdToken: _userIdToken,
        vaultSeulement: widget.ajoutCarte,
        creer: _creerDepuisSdk,
        approuve: _approuveDepuisSdk,
        erreur: (erreur) {
          if (!mounted) return;
          setState(() {
            _enCours = false;
            _erreur = messageErreurPaiementPropre(
              erreur,
              ajoutCarte: widget.ajoutCarte,
            );
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _sdkPret = true;
        _sdkEnCours = false;
        _messageChamps = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sdkEnCours = false;
        _messageChamps = 'Nouvelle carte indisponible pour le moment.';
      });
    }
  }

  /// Callback createOrder ou createVaultSetupToken du SDK.
  Future<String> _creerDepuisSdk() async {
    try {
      final api = context.read<AppState>().api;
      if (widget.ajoutCarte) {
        final data = await api.creerSetupTokenCartePaypal();
        final token = _texte(data, ['setup_token', 'vault_setup_token', 'id']);
        if (token == null) {
          throw StateError('Carte non enregistrée. Réessayez.');
        }
        return token;
      }
      final commande = await widget.creerCommande!(
        enregistrerCarte: _enregistrer,
        carteId: null,
      );
      final orderId = _texte(commande, ['order_id', 'id']);
      if (orderId == null) {
        throw StateError('Paiement indisponible pour le moment. Réessayez.');
      }
      return orderId;
    } catch (e) {
      final message = messageErreurPaiementPropre(
        e,
        ajoutCarte: widget.ajoutCarte,
      );
      if (mounted) {
        setState(() {
          _enCours = false;
          _erreur = message;
        });
      }
      throw StateError(message);
    }
  }

  /// Callback onApprove du SDK, capture ou vault serveur.
  Future<void> _approuveDepuisSdk(String id, bool vault) async {
    try {
      final api = context.read<AppState>().api;
      final Map<String, dynamic> resultat;
      if (vault || widget.ajoutCarte) {
        resultat = await api.enregistrerCartePaypal(id);
      } else {
        resultat = await widget.capturerCommande!(id);
      }
      if (!mounted) return;
      Navigator.of(context).pop(resultat);
    } catch (e) {
      final message = messageErreurPaiementPropre(
        e,
        ajoutCarte: widget.ajoutCarte,
      );
      if (mounted) {
        setState(() {
          _enCours = false;
          _erreur = message;
        });
      }
      throw StateError(message);
    }
  }

  bool get _peutPayer {
    if (!_charge || _enCours) return false;
    if (widget.ajoutCarte) return _sdkPret;
    if (!_autreCarte && _carteChoisieId != null) return true;
    return _sdkPret;
  }

  Future<void> _payer() async {
    if (!_peutPayer) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      if (!widget.ajoutCarte && !_autreCarte && _carteChoisieId != null) {
        final commande = await widget.creerCommande!(
          enregistrerCarte: false,
          carteId: _carteChoisieId,
        );
        if (!mounted) return;
        final statut = _texte(commande, ['statut', 'status']);
        final orderId = _texte(commande, ['order_id', 'id']);
        if (statut == 'active' ||
            statut == 'deja_active' ||
            statut == 'completed' ||
            orderId == null) {
          Navigator.of(context).pop(commande);
          return;
        }
        final capture = await widget.capturerCommande!(orderId);
        if (!mounted) return;
        Navigator.of(context).pop(capture);
        return;
      }
      // Nouvelle carte, soumission des champs hébergés PayPal.
      // onApprove ferme la feuille avec la capture serveur.
      await _champs.soumettre();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enCours = false;
        _erreur = messageErreurPaiementPropre(e, ajoutCarte: widget.ajoutCarte);
      });
    }
  }

  void _choisirCarte(CartePaiementInfo carte) {
    if (_enCours) return;
    setState(() {
      _carteChoisieId = carte.id;
      _autreCarte = false;
      _erreur = null;
    });
  }

  void _choisirAutreCarte() {
    if (_enCours) return;
    setState(() {
      _autreCarte = true;
      _erreur = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final basClavier = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: Container(
        key: const Key('paiement-paypal-sheet'),
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(14, 10, 14, 16 + basClavier),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: PaletteEsc.bordure,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.ajoutCarte ? 'Carte de paiement' : 'Paiement',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fermer',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed:
                            _enCours ? null : () => Navigator.of(context).pop(),
                        icon: const IconeLucide(
                          nom: 'x',
                          taille: 22,
                          couleur: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!widget.ajoutCarte) ...[
                    _carteTotal(),
                    const SizedBox(height: 12),
                  ],
                  _surfacePaiement(),
                  if (!widget.ajoutCarte) ...[
                    const SizedBox(height: 12),
                    _carteEnregistrer(),
                  ],
                  if (_erreur != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _erreur!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.rouge,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('payer-total-paypal'),
                    onPressed: _peutPayer ? _payer : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: PaletteEsc.bleu,
                      foregroundColor: PaletteEsc.blanc,
                      disabledBackgroundColor: PaletteEsc.boutonSecondaire,
                      disabledForegroundColor: PaletteEsc.texteSecondaire,
                      minimumSize: const Size(44, 54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child:
                        _enCours
                            ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: PaletteEsc.blanc,
                              ),
                            )
                            : Text(
                              widget.ajoutCarte
                                  ? 'Enregistrer la carte'
                                  : 'Payer ${widget.totalSecondaireLibelle ?? widget.totalLibelle}',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color:
                                    _peutPayer
                                        ? PaletteEsc.blanc
                                        : PaletteEsc.texteSecondaire,
                              ),
                            ),
                  ),
                  if (!widget.ajoutCarte) ...[
                    const SizedBox(height: 10),
                    Text(
                      widget.mentionBas!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _carteTotal() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          if (widget.lignesRecap.isNotEmpty) ...[
            LignesRecapPack(lignes: widget.lignesRecap),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Total à payer',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
              Text(
                widget.totalLibelle!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: PaletteEsc.texte,
                ),
              ),
            ],
          ),
          if (widget.totalSecondaireLibelle != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total PayPal',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
                Text(
                  widget.totalSecondaireLibelle!,
                  key: const Key('total-cad-fige-paypal'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.texte,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Monnaie',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
              Text(
                widget.monnaie!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texte,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _surfacePaiement() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuPale,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              IconeLucide(nom: 'lock', taille: 18, couleur: PaletteEsc.bleu),
              SizedBox(width: 8),
              Text(
                'Paiement sécurisé',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_charge)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (!widget.ajoutCarte)
              for (final carte in _cartes) ...[
                CartePaiementLigne(
                  key: Key('carte-enregistree-${carte.id}'),
                  carte: carte,
                  fond: PaletteEsc.blanc,
                  montrerChoix: true,
                  choisie: !_autreCarte && _carteChoisieId == carte.id,
                  onTap: () => _choisirCarte(carte),
                ),
                const SizedBox(height: 10),
              ],
            if (!widget.ajoutCarte && _cartes.isNotEmpty)
              Center(
                child: TextButton(
                  key: const Key('autre-carte-paypal'),
                  onPressed: _choisirAutreCarte,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: PaletteEsc.bleu,
                  ),
                  child: Text(
                    'Autre carte',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight:
                          _autreCarte ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (!widget.ajoutCarte && _cartes.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text(
                  'Aucune carte',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
            Listener(
              onPointerDown: (_) => _choisirAutreCarte(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _champHeberge(
                    libelle: 'Nom sur la carte',
                    type: 'name',
                    cle: 'champ-nom-paypal',
                  ),
                  const SizedBox(height: 10),
                  _champHeberge(
                    libelle: 'Numéro de carte',
                    type: 'number',
                    cle: 'champ-numero-paypal',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _champHeberge(
                          libelle: 'Date d’expiration',
                          type: 'expiry',
                          cle: 'champ-expiration-paypal',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _champHeberge(
                          libelle: 'CVC',
                          type: 'cvv',
                          cle: 'champ-cvc-paypal',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_messageChamps != null) ...[
              const SizedBox(height: 10),
              Text(
                _messageChamps!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ] else if (_sdkEnCours) ...[
              const SizedBox(height: 10),
              const Text(
                'Chargement des champs sécurisés…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _champHeberge({
    required String libelle,
    required String type,
    required String cle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          key: Key(cle),
          height: 54,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  _autreCarte || widget.ajoutCarte
                      ? PaletteEsc.bordure
                      : PaletteEsc.ligne,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: SizedBox(height: 52, child: _champs.champ(type)),
          ),
        ),
      ],
    );
  }

  Widget _carteEnregistrer() {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Enregistrer la carte',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
            ),
          ),
          Switch(
            key: const Key('enregistrer-carte-paypal'),
            value: _enregistrer,
            activeThumbColor: PaletteEsc.blanc,
            activeTrackColor: PaletteEsc.bleu,
            onChanged:
                _enCours
                    ? null
                    : (valeur) => setState(() => _enregistrer = valeur),
          ),
        ],
      ),
    );
  }
}
