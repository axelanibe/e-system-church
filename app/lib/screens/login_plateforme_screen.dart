import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/villes_pays.dart';
import '../widgets/common_widgets.dart';
import '../widgets/logo_app.dart';
import '../widgets/selecteur_indicatif_pays.dart';

/// Modèle commun Connexion église et Plateforme, maquette exacte.
/// Fond blanc pur, logo, carte en haut, bouton juste sous la carte.
/// Même modèle mère, tutelle, fidèle et Plateforme.
/// Aucun œil mot de passe.
///
/// Indicatif automatique sans GPS, aucune autorisation.
/// Ordre validé : choix manuel mémorisé d'abord, pays IP du
/// serveur ensuite, locale et fuseau de l'appareil en repli,
/// dernier pays réussi ensuite, Côte d'Ivoire en dernier repli.
/// Aucune écriture explicative à l'écran.
/// Lettre tapée, courriel, indicatif retiré. Plus tapé, indicatif
/// international gardé. Numéro local seulement sinon.
enum ModeIdentifiantConnexion { telephone, courriel, international }

enum SourcePaysConnexion { ip, detecte, manuel, dernier }

ModeIdentifiantConnexion modeIdentifiantConnexion(String saisie) {
  final texte = saisie.trim();
  if (texte.startsWith('+')) return ModeIdentifiantConnexion.international;
  if (RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ@]').hasMatch(texte)) {
    return ModeIdentifiantConnexion.courriel;
  }
  return ModeIdentifiantConnexion.telephone;
}

String _chiffres(String saisie) => saisie.replaceAll(RegExp(r'\D'), '');

/// Pays de l'appareil, repli après le pays IP du serveur.
/// Fuseau de l'appareil d'abord, région de locale ensuite.
/// France de locale en voyage au Canada donne Canada.
/// Aucun GPS, aucune autorisation. Null si rien de sûr.
String? detecterPaysConnexionClair({
  Locale? locale,
  DateTime? maintenant,
  String? fuseauNom,
}) {
  final lieu = locale ?? WidgetsBinding.instance.platformDispatcher.locale;
  final instant = maintenant ?? DateTime.now();
  final fuseau = (fuseauNom ?? instant.timeZoneName).toLowerCase();
  if (fuseau.contains('abidjan')) return 'CI';
  if (fuseau.contains('paris')) return 'FR';
  if (RegExp(
    r'toronto|vancouver|montreal|montréal|winnipeg|edmonton|halifax|regina|whitehorse|yellowknife|iqaluit|moncton',
  ).hasMatch(fuseau)) {
    return 'CA';
  }
  final decalage = instant.timeZoneOffset.inHours;
  if (lieu.languageCode == 'fr') {
    if (RegExp(r'^(est|edt|ast|adt|cst|cdt|mst|mdt|pst|pdt)')
            .hasMatch(fuseau) ||
        (decalage <= -4 && decalage >= -8)) {
      return 'CA';
    }
    if (RegExp(r'^(cet|cest)').hasMatch(fuseau) ||
        decalage == 1 ||
        decalage == 2) {
      return 'FR';
    }
  }
  final region = lieu.countryCode?.toUpperCase();
  if (region != null && indicatifsPays.any((p) => p.iso == region)) {
    return region;
  }
  return null;
}

String detecterPaysConnexion({
  Locale? locale,
  DateTime? maintenant,
  String? fuseauNom,
}) {
  return detecterPaysConnexionClair(
        locale: locale,
        maintenant: maintenant,
        fuseauNom: fuseauNom,
      ) ??
      'CI';
}

/// Code pays propre et connu de la liste, sinon null.
/// Canada inclus, comme tous les pays de la liste partagée.
String? paysConnuConnexion(String? iso) {
  final code = (iso ?? '').trim().toUpperCase();
  if (code.length != 2) return null;
  return indicatifsPays.any((p) => p.iso == code) ? code : null;
}

/// Résolution pure, ordre validé : manuel, IP serveur, locale
/// appareil, dernier réussi, Côte d'Ivoire. Testée sans réseau.
({String iso, SourcePaysConnexion source}) resoudrePaysConnexion({
  String? manuel,
  String? ip,
  String? locale,
  String? dernier,
}) {
  final choixManuel = paysConnuConnexion(manuel);
  if (choixManuel != null) {
    return (iso: choixManuel, source: SourcePaysConnexion.manuel);
  }
  final paysIp = paysConnuConnexion(ip);
  if (paysIp != null) return (iso: paysIp, source: SourcePaysConnexion.ip);
  final paysLocale = paysConnuConnexion(locale);
  if (paysLocale != null) {
    return (iso: paysLocale, source: SourcePaysConnexion.detecte);
  }
  final paysDernier = paysConnuConnexion(dernier);
  if (paysDernier != null) {
    return (iso: paysDernier, source: SourcePaysConnexion.dernier);
  }
  return (iso: 'CI', source: SourcePaysConnexion.detecte);
}

/// Pays IP lu chez le serveur, route publique sans compte.
/// Null si le serveur ne connaît pas le pays, si le réseau
/// échoue ou si la réponse dépasse le délai court. Jamais
/// bloquant, jamais d'autorisation demandée.
Future<String?> recupererPaysIpServeur(String baseUrl) async {
  try {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return null;
    final reponse = await http
        .get(Uri.parse('$base/public/pays'))
        .timeout(const Duration(milliseconds: 2500));
    if (reponse.statusCode != 200) return null;
    final corps = jsonDecode(reponse.body);
    if (corps is! Map) return null;
    return paysConnuConnexion(corps['pays']?.toString());
  } catch (_) {
    return null;
  }
}

/// Base API du contexte, défaut si aucun état n'est monté.
String baseUrlPaysDepuisContexte(BuildContext context) {
  try {
    return context.read<AppState>().apiBaseUrl;
  } catch (_) {
    return AppConfig.defaultApiBaseUrl;
  }
}

String exempleNumeroConnexion(String iso) {
  return switch (iso) {
    'CI' => '07 00 00 00 00',
    'FR' => '06 00 00 00 00',
    'CA' => '514 000 0000',
    'BE' => '0470 00 00 00',
    'CH' => '079 000 00 00',
    'US' => '202 000 0000',
    _ => 'Numéro',
  };
}

String _formatLocal(String chiffres, String iso) {
  final tailles = switch (iso) {
    'CA' || 'US' => const [3, 3, 4],
    'CI' || 'FR' => const [2, 2, 2, 2, 2],
    _ => const [3, 3, 3, 3, 3],
  };
  final morceaux = <String>[];
  var debut = 0;
  for (final taille in tailles) {
    if (debut >= chiffres.length) break;
    final fin = (debut + taille).clamp(0, chiffres.length);
    morceaux.add(chiffres.substring(debut, fin));
    debut = fin;
  }
  if (debut < chiffres.length) morceaux.add(chiffres.substring(debut));
  return morceaux.join(' ');
}

IndicatifPays? _paysInternational(String saisie, String isoPrefere) {
  final chiffres = _chiffres(saisie);
  final candidats =
      indicatifsPays
          .where((p) => chiffres.startsWith(p.indicatif.substring(1)))
          .toList()
        ..sort((a, b) => b.indicatif.length.compareTo(a.indicatif.length));
  if (candidats.isEmpty) return null;
  final longueur = candidats.first.indicatif.length;
  final memes = candidats.where((p) => p.indicatif.length == longueur);
  for (final pays in memes) {
    if (pays.iso == isoPrefere) return pays;
  }
  const ordre = ['CA', 'CI', 'FR', 'BE', 'CH', 'US', 'GB'];
  for (final iso in ordre) {
    for (final pays in memes) {
      if (pays.iso == iso) return pays;
    }
  }
  return candidats.first;
}

/// Numéro complet affiché en retour discret, comme la maquette.
String numeroCompletConnexion(String iso, String saisie) {
  final mode = modeIdentifiantConnexion(saisie);
  final chiffres = _chiffres(saisie);
  if (mode == ModeIdentifiantConnexion.international) {
    final pays = _paysInternational(saisie, iso);
    if (pays == null) return '+${_formatLocal(chiffres, '')}';
    final local = chiffres.substring(pays.indicatif.length - 1);
    return '${pays.indicatif} ${_formatLocal(local, pays.iso)}'.trim();
  }
  if (chiffres.isEmpty) return '';
  final pays = indicatifParIso(iso);
  return '${pays.indicatif} ${_formatLocal(chiffres, pays.iso)}';
}

/// Identifiant envoyé au serveur. Courriel tel quel, international
/// tel quel, local préfixé par le drapeau choisi ou détecté.
String identifiantConnexionCompose(String iso, String saisie) {
  final texte = saisie.trim();
  if (modeIdentifiantConnexion(texte) != ModeIdentifiantConnexion.telephone) {
    return texte;
  }
  return composerTelephoneAvecIndicatif(indicatifParIso(iso).indicatif, texte);
}

String? validerIdentifiantConnexion(String? valeur) {
  final texte = (valeur ?? '').trim();
  if (texte.isEmpty) return 'Vérifie ton courriel ou ton numéro.';
  if (modeIdentifiantConnexion(texte) == ModeIdentifiantConnexion.courriel) {
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(texte)
        ? null
        : 'Vérifie ton courriel ou ton numéro.';
  }
  final chiffres = _chiffres(texte);
  return chiffres.length >= 8 && chiffres.length <= 15
      ? null
      : 'Vérifie ton courriel ou ton numéro.';
}

/// Pays de connexion gardé sur l'appareil.
/// Manuel mémorisé, IP serveur, locale, dernier réussi.
/// Le pays IP reste lisible même sous choix manuel, pour le
/// sélecteur Pays de Créer une église.
class ControleurPaysConnexion extends ChangeNotifier {
  ControleurPaysConnexion({
    String? isoInitial,
    String? baseUrl,
    Future<String?> Function()? recupererPaysIp,
    FlutterSecureStorage? stockage,
    String? localeIso,
  }) : _iso = paysConnuConnexion(isoInitial) ?? detecterPaysConnexion(),
       _fige = isoInitial != null,
       _baseUrl = baseUrl ?? AppConfig.defaultApiBaseUrl,
       _recupererPaysIp = recupererPaysIp,
       _stockage = stockage ?? const FlutterSecureStorage(),
       _localeIso = localeIso;

  static const _cleManuelle = 'esc_connexion_pays_manuel';
  static const _cleDernier = 'esc_connexion_pays_dernier';

  final FlutterSecureStorage _stockage;
  final String _baseUrl;
  final Future<String?> Function()? _recupererPaysIp;
  final String? _localeIso;

  String _iso;
  final bool _fige;
  SourcePaysConnexion _source = SourcePaysConnexion.detecte;
  String? _paysIp;
  bool _choixExplicite = false;
  bool _dispose = false;

  String get iso => _iso;
  IndicatifPays get pays => indicatifParIso(_iso);
  SourcePaysConnexion get source => _source;

  /// Pays IP serveur, null tant qu'il n'est pas lu ou inconnu.
  String? get paysIp => _paysIp;

  Future<void> charger() async {
    if (_fige) return;
    String? manuel;
    String? dernier;
    try {
      manuel = await _stockage.read(key: _cleManuelle);
      dernier = await _stockage.read(key: _cleDernier);
    } catch (_) {
      // Stockage indisponible, détection gardée.
    }
    String? ip;
    try {
      ip = await (_recupererPaysIp?.call() ?? recupererPaysIpServeur(_baseUrl));
    } catch (_) {
      ip = null;
    }
    _paysIp = paysConnuConnexion(ip);
    // Choix fait pendant la lecture, jamais écrasé.
    if (_choixExplicite) {
      if (!_dispose) notifyListeners();
      return;
    }
    final resolu = resoudrePaysConnexion(
      manuel: manuel,
      ip: _paysIp,
      locale: _localeIso ?? detecterPaysConnexionClair(),
      dernier: dernier,
    );
    _iso = resolu.iso;
    _source = resolu.source;
    if (!_dispose) notifyListeners();
  }

  Future<void> choisir(String iso) async {
    final code = paysConnuConnexion(iso);
    if (code == null) return;
    _iso = code;
    _source = SourcePaysConnexion.manuel;
    _choixExplicite = true;
    if (!_dispose) notifyListeners();
    try {
      await _stockage.write(key: _cleManuelle, value: code);
    } catch (_) {
      // Choix gardé pour la session si le stockage refuse.
    }
  }

  /// Pays de l'église choisi dans le formulaire, indicatif suivi.
  /// Explicite pour la session, jamais mémorisé comme manuel.
  void definirDepuisPays(String iso) {
    final code = paysConnuConnexion(iso);
    if (code == null) return;
    _iso = code;
    _source = SourcePaysConnexion.detecte;
    _choixExplicite = true;
    if (!_dispose) notifyListeners();
  }

  /// Après un vrai succès serveur seulement.
  Future<void> marquerSucces(String saisie) async {
    final mode = modeIdentifiantConnexion(saisie);
    if (mode == ModeIdentifiantConnexion.courriel) return;
    final isoSucces = mode == ModeIdentifiantConnexion.international
        ? (_paysInternational(saisie, _iso)?.iso ?? _iso)
        : _iso;
    await marquerSuccesPays(isoSucces);
  }

  /// Dernier pays réussi, création sans téléphone par exemple.
  Future<void> marquerSuccesPays(String iso) async {
    final code = paysConnuConnexion(iso);
    if (code == null) return;
    try {
      await _stockage.write(key: _cleDernier, value: code);
    } catch (_) {
      // Succès déjà acquis, rien à bloquer.
    }
  }

  @override
  void dispose() {
    _dispose = true;
    super.dispose();
  }
}

String _sansAccents(String texte) {
  const remplacements = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ÿ': 'y',
    '’': "'",
  };
  var sortie = texte.toLowerCase();
  remplacements.forEach((a, b) => sortie = sortie.replaceAll(a, b));
  return sortie;
}

/// Champ unique Courriel ou téléphone, maquette exacte.
/// Drapeau et indicatif en petit dans le champ, numéro local
/// seulement. Toucher le drapeau ouvre la recherche pays.
class ChampIdentifiantConnexion extends StatefulWidget {
  const ChampIdentifiantConnexion({
    super.key,
    required this.controller,
    required this.pays,
    this.libelle = 'Courriel ou téléphone',
    this.telephoneSeul = false,
    this.facultatif = false,
  });

  final TextEditingController controller;
  final ControleurPaysConnexion pays;
  final String libelle;

  /// Téléphone seul, Créer une église. Drapeau toujours visible.
  final bool telephoneSeul;
  final bool facultatif;

  @override
  State<ChampIdentifiantConnexion> createState() =>
      _ChampIdentifiantConnexionState();
}

class _ChampIdentifiantConnexionState extends State<ChampIdentifiantConnexion> {
  final _rechercheController = TextEditingController();
  bool _panneauOuvert = false;
  String _requete = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rafraichir);
    widget.pays.addListener(_rafraichir);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rafraichir);
    widget.pays.removeListener(_rafraichir);
    _rechercheController.dispose();
    super.dispose();
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  List<IndicatifPays> get _paysAffiches {
    const epingles = [
      'CA',
      'CI',
      'FR',
      'BE',
      'CH',
      'SN',
      'CM',
      'CD',
      'CG',
      'GA',
      'BJ',
      'TG',
      'US',
      'GB',
    ];
    final q = _sansAccents(_requete.trim());
    final tries = [...indicatifsPays]..sort((a, b) => a.nom.compareTo(b.nom));
    if (q.isNotEmpty) {
      return tries
          .where(
            (p) =>
                _sansAccents(p.nom).contains(q) ||
                p.iso.toLowerCase() == q ||
                p.indicatif.contains(q),
          )
          .take(60)
          .toList();
    }
    return [
      ...epingles.map(indicatifParIso),
      ...tries.where((p) => !epingles.contains(p.iso)),
    ].take(60).toList();
  }

  @override
  Widget build(BuildContext context) {
    final saisie = widget.controller.text;
    final mode = modeIdentifiantConnexion(saisie);
    final pays = widget.pays.pays;
    return FormField<String>(
      initialValue: saisie,
      validator: (v) {
        if (widget.facultatif && (v ?? '').trim().isEmpty) return null;
        if (widget.telephoneSeul &&
            modeIdentifiantConnexion(v ?? '') ==
                ModeIdentifiantConnexion.courriel) {
          return 'Vérifie ton numéro.';
        }
        return validerIdentifiantConnexion(v);
      },
      builder: (etat) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              constraints: const BoxConstraints(minHeight: 52),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: etat.hasError ? PaletteEsc.rouge : PaletteEsc.ligne,
                ),
              ),
              child: Row(
                children: [
                  if (mode == ModeIdentifiantConnexion.telephone ||
                      widget.telephoneSeul)
                    Semantics(
                      button: true,
                      label: 'Changer de pays, ${pays.nom} ${pays.indicatif}',
                      child: InkWell(
                        onTap: () =>
                            setState(() => _panneauOuvert = !_panneauOuvert),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
                          decoration: const BoxDecoration(
                            border: Border(
                              right: BorderSide(color: PaletteEsc.ligne),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                drapeauPays(pays.iso),
                                style: const TextStyle(fontSize: 20),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                pays.indicatif,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const IconeLucide(
                                nom: 'chevron-down',
                                taille: 16,
                                couleur: PaletteEsc.texteSecondaire,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.username],
                      onChanged: etat.didChange,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        color: PaletteEsc.texte,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                        hintText: mode == ModeIdentifiantConnexion.courriel
                            ? 'courriel@exemple.ci'
                            : exempleNumeroConnexion(pays.iso),
                        hintStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_panneauOuvert &&
                (mode == ModeIdentifiantConnexion.telephone ||
                    widget.telephoneSeul)) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PaletteEsc.ligne),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _rechercheController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      onChanged: (v) => setState(() => _requete = v),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        color: PaletteEsc.texte,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Rechercher un pays',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: PaletteEsc.ligne),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: _paysAffiches.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('Aucun pays'),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: _paysAffiches.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: PaletteEsc.ligne,
                              ),
                              itemBuilder: (context, i) {
                                final choix = _paysAffiches[i];
                                final actif = choix.iso == pays.iso;
                                return Material(
                                  color: actif
                                      ? PaletteEsc.bleuPale
                                      : PaletteEsc.blanc,
                                  child: InkWell(
                                    onTap: () {
                                      widget.pays.choisir(choix.iso);
                                      setState(() {
                                        _panneauOuvert = false;
                                        _requete = '';
                                        _rechercheController.clear();
                                      });
                                    },
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minHeight: 48,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            drapeauPays(choix.iso),
                                            style: const TextStyle(
                                              fontSize: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              choix.nom,
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: actif
                                                    ? PaletteEsc.bleuFonce
                                                    : PaletteEsc.texte,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            choix.indicatif,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: PaletteEsc.texteSecondaire,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ],
            if (etat.hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
                child: Text(
                  etat.errorText!,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PaletteEsc.rouge,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Champ simple du modèle Connexion. Libellé 13, écart 6,
/// saisie rayon 12, aucun œil, aucune icône ancienne.
class ChampTexteConnexion extends StatelessWidget {
  const ChampTexteConnexion({
    super.key,
    required this.controller,
    required this.libelle,
    this.aide,
    this.masque = false,
    this.clavier,
    this.action,
    this.autofill,
    this.onSubmitted,
    this.validateur,
  });

  final TextEditingController controller;
  final String libelle;
  final String? aide;
  final bool masque;
  final TextInputType? clavier;
  final TextInputAction? action;
  final List<String>? autofill;
  final void Function(String)? onSubmitted;
  final String? Function(String?)? validateur;

  @override
  Widget build(BuildContext context) {
    final bordure = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PaletteEsc.ligne),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            libelle,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            obscureText: masque,
            keyboardType: clavier,
            textInputAction: action,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            autofillHints: autofill,
            onFieldSubmitted: onSubmitted,
            validator: validateur,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              color: PaletteEsc.texte,
            ),
            decoration: InputDecoration(
              hintText: aide,
              hintStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: PaletteEsc.texteSecondaire,
              ),
              filled: true,
              fillColor: PaletteEsc.blanc,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
              border: bordure,
              enabledBorder: bordure,
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: PaletteEsc.bleu,
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PaletteEsc.rouge),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: PaletteEsc.rouge,
                  width: 1.5,
                ),
              ),
              errorStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.rouge,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte Connexion maquette. Blanc, bord fin, rayon 18,
/// intérieur 18, 16, 8, ombre douce.
class CarteConnexionMaquette extends StatelessWidget {
  const CarteConnexionMaquette({
    super.key,
    required this.child,
    this.auth = true,
  });

  final Widget child;

  /// Vrai Connexion et Plateforme, bord et ombre maquette.
  /// Faux formulaires entrée, carte blanche simple.
  final bool auth;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(18),
        border: auth ? Border.all(color: PaletteEsc.ligne) : null,
        boxShadow: auth
            ? const [
                BoxShadow(
                  color: Color(0x0F050505),
                  blurRadius: 28,
                  offset: Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// Bouton principal juste sous la carte, hauteur 54, rayon 14.
class BoutonConnexionMaquette extends StatelessWidget {
  const BoutonConnexionMaquette({
    super.key,
    required this.libelle,
    required this.onPressed,
  });

  final String libelle;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SizedBox(
        height: 54,
        child: FilledButton(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith(
              (etats) => etats.contains(WidgetState.pressed)
                  ? PaletteEsc.bleuFonce
                  : PaletteEsc.bleu,
            ),
            foregroundColor: const WidgetStatePropertyAll(PaletteEsc.blanc),
            elevation: const WidgetStatePropertyAll(0),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          onPressed: onPressed,
          child: Text(libelle),
        ),
      ),
    );
  }
}

/// Logo 88 en haut, titre et sous titre facultatifs.
class EnteteConnexionMaquette extends StatelessWidget {
  const EnteteConnexionMaquette({super.key, this.titre, this.sousTitre});

  final String? titre;
  final String? sousTitre;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 14),
      child: Column(
        children: [
          const LogoApp(taille: 88, anime: true),
          if (titre != null) ...[
            const SizedBox(height: 10),
            Text(
              titre!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.7,
                height: 1.15,
                color: PaletteEsc.texte,
              ),
            ),
          ],
          if (sousTitre != null) ...[
            const SizedBox(height: 5),
            Text(
              sousTitre!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Barre haute maquette. Retour en mot, titre 18, bord bas fin.
class BarreRetourConnexion extends StatelessWidget {
  const BarreRetourConnexion({super.key, required this.titre, this.onRetour});

  final String titre;
  final VoidCallback? onRetour;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border(bottom: BorderSide(color: PaletteEsc.ligne)),
      ),
      padding: const EdgeInsets.fromLTRB(6, 7, 12, 7),
      child: Row(
        children: [
          RetourMotMaquette(onPressed: onRetour),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              titre,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.15,
                color: PaletteEsc.texte,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Erreur courte dans la carte, rouge maquette.
class ErreurConnexionMaquette extends StatelessWidget {
  const ErreurConnexionMaquette({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
      child: Text(
        message,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: PaletteEsc.rouge,
        ),
      ),
    );
  }
}

/// Connexion Plateforme, maquette exacte. Logo 88, titre
/// Plateforme, Super admin seulement, carte blanche, bouton
/// juste sous la carte, aucun œil. Retour en mot visible.
/// Double authentification demandée seulement si le compte
/// l'exige, réponse serveur code_2fa_requis.
class LoginPlateformeScreen extends StatefulWidget {
  const LoginPlateformeScreen({super.key, this.paysInitial});

  final String? paysInitial;

  @override
  State<LoginPlateformeScreen> createState() => _LoginPlateformeScreenState();
}

class _LoginPlateformeScreenState extends State<LoginPlateformeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifiantController = TextEditingController();
  final _passwordController = TextEditingController();
  final _code2faController = TextEditingController();
  late final ControleurPaysConnexion _pays;
  bool _loading = false;
  bool _demande2fa = false;
  String? _error;
  String? _attente;

  @override
  void initState() {
    super.initState();
    _pays = ControleurPaysConnexion(
      isoInitial: widget.paysInitial,
      baseUrl: baseUrlPaysDepuisContexte(context),
    );
    _pays.charger();
    // Réveil serveur pendant la saisie, échec silencieux.
    context.read<AppState>().reveillerServeur();
  }

  @override
  void dispose() {
    _identifiantController.dispose();
    _passwordController.dispose();
    _code2faController.dispose();
    _pays.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
      _attente = null;
    });
    try {
      final saisie = _identifiantController.text.trim();
      await context.read<AppState>().login(
        identifiant: identifiantConnexionCompose(_pays.iso, saisie),
        password: _passwordController.text,
        plateforme: true,
        code2fa: _demande2fa ? _code2faController.text.trim() : null,
        onMessageAttente: (message) {
          if (mounted) setState(() => _attente = message);
        },
      );
      await _pays.marquerSucces(saisie);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) {
        if (e is ApiException && e.code == 'code_2fa_requis') {
          setState(() {
            _demande2fa = true;
            _error = 'Saisissez votre code à 6 chiffres.';
          });
        } else {
          setState(() => _error = messageErreurConnexion(e));
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _attente = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: RetourMotMaquette(),
                    ),
                    const EnteteConnexionMaquette(
                      titre: 'Plateforme',
                      sousTitre: 'Super admin seulement',
                    ),
                    CarteConnexionMaquette(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ChampIdentifiantConnexion(
                            controller: _identifiantController,
                            pays: _pays,
                          ),
                          ChampTexteConnexion(
                            controller: _passwordController,
                            libelle: 'Mot de passe',
                            aide: 'Mot de passe',
                            masque: true,
                            action: TextInputAction.done,
                            autofill: const [AutofillHints.password],
                            onSubmitted: (_) => _login(),
                            validateur: (v) {
                              if (v == null || v.isEmpty) {
                                return 'Écris ton mot de passe.';
                              }
                              return null;
                            },
                          ),
                          if (_demande2fa)
                            ChampTexteConnexion(
                              controller: _code2faController,
                              libelle: 'Code à 6 chiffres',
                              aide: '000000',
                              clavier: TextInputType.number,
                              action: TextInputAction.done,
                              autofill: const [AutofillHints.oneTimeCode],
                              onSubmitted: (_) => _login(),
                              validateur: (v) {
                                if (v == null ||
                                    !RegExp(r'^\d{6}$').hasMatch(v.trim())) {
                                  return 'Le code compte 6 chiffres.';
                                }
                                return null;
                              },
                            ),
                          if (_error != null)
                            ErreurConnexionMaquette(message: _error!),
                        ],
                      ),
                    ),
                    BoutonConnexionMaquette(
                      libelle: _loading ? 'Connexion…' : 'Se connecter',
                      onPressed: _loading ? null : _login,
                    ),
                    MessageAttenteConnexion(message: _attente),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
