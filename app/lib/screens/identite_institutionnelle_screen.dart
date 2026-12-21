import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/identite.dart';
import '../state/app_state.dart';
import '../utils/logo_eglise.dart';
import '../widgets/common_widgets.dart';
import '../widgets/flux_logo.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Identité institutionnelle (phase 2, `GET` / `PATCH /identite`) :
/// l'église mère définit son identité, ses branches en héritent.
/// Deux sections seulement : informations de l'église, puis logo et
/// identité visuelle. Les champs JSONB (infos légales, couleurs au-delà
/// de la principale, paramètres des documents) ne sont pas éditables
/// dans cette phase : ils ne sont ni affichés ni envoyés.
class IdentiteInstitutionnelleScreen extends StatefulWidget {
  const IdentiteInstitutionnelleScreen({super.key, this.sansAppBar = false});

  /// Sans barre de titre, intégré à l'écran fusionné du lot 5.
  final bool sansAppBar;

  @override
  State<IdentiteInstitutionnelleScreen> createState() =>
      _IdentiteInstitutionnelleScreenState();
}

class _IdentiteInstitutionnelleScreenState
    extends State<IdentiteInstitutionnelleScreen> {
  late Future<IdentiteInstitutionnelle> _future;
  IdentiteInstitutionnelle? _identite;
  final Map<String, TextEditingController> _controleurs = {};
  String _statut = 'brouillon';
  bool _enregistrement = false;
  bool _logoEnvoi = false;

  /// Clés JSON des champs éditables, dans l'ordre d'affichage.
  // Tranche Formulaires (21 nov. 2026) : chaque champ porte son aide
  // concrète (exemple plutôt que règle).
  static const _champs = [
    ('nom_officiel', 'Nom officiel', 'Ex. Église Évangélique de Cocody'),
    ('sigle', 'Sigle', 'Ex. EEC'),
    ('slogan', 'Slogan', 'Ex. L’église sans frontière'),
    ('adresse', 'Adresse', 'Ex. Cocody, rue des Jardins'),
    ('ville', 'Ville', 'Ex. Abidjan'),
    ('pays', 'Pays', 'Ex. Côte d’Ivoire'),
    ('telephone', 'Téléphone', 'Ex. 07 07 07 07 07'),
    ('email', 'E-mail', 'Ex. contact@eglise.ci'),
    ('site_web', 'Site web', 'Ex. https://www.moneglise.ci'),
    (
      'numero_enregistrement',
      'Numéro d’enregistrement',
      'Numéro officiel de l’église, si elle en a un.',
    ),
    (
      'ncc',
      'Numéro de compte contribuable (NCC)',
      'Numéro délivré par la DGI. Il sert au dépôt SYCEBNL sur e-impots.',
    ),
    ('devise', 'Devise', 'Ex. FCFA'),
    ('fuseau_horaire', 'Fuseau horaire', 'Ex. Africa/Abidjan'),
    ('description', 'Description', 'Ce que les visiteurs doivent savoir.'),
  ];

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    for (final c in _controleurs.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _charger() {
    _future = context.read<AppState>().api.getIdentite().then((identite) {
      _remplir(identite);
      if (mounted) setState(() {});
      return identite;
    });
  }

  void _remplir(IdentiteInstitutionnelle identite) {
    _identite = identite;
    _statut = identite.statut ?? 'brouillon';
    for (final c in _controleurs.values) {
      c.dispose();
    }
    _controleurs.clear();
    for (final (cle, _, _) in _champs) {
      _controleurs[cle] = TextEditingController(
        text: _valeur(identite, cle) ?? '',
      );
    }
    _controleurs['couleur_principale'] = TextEditingController(
      text: identite.couleurPrincipale ?? '',
    );
  }

  static String? _valeur(IdentiteInstitutionnelle identite, String cle) {
    switch (cle) {
      case 'nom_officiel':
        return identite.nomOfficiel;
      case 'sigle':
        return identite.sigle;
      case 'slogan':
        return identite.slogan;
      case 'adresse':
        return identite.adresse;
      case 'ville':
        return identite.ville;
      case 'pays':
        return identite.pays;
      case 'telephone':
        return identite.telephone;
      case 'email':
        return identite.email;
      case 'site_web':
        return identite.siteWeb;
      case 'numero_enregistrement':
        return identite.numeroEnregistrement;
      case 'ncc':
        return identite.ncc;
      case 'devise':
        return identite.devise;
      case 'fuseau_horaire':
        return identite.fuseauHoraire;
      case 'description':
        return identite.description;
      default:
        return null;
    }
  }

  /// Vrai quand l'utilisateur peut modifier : mère et admin d'église.
  /// Une annexe est toujours en lecture seule, même quand sa mère n'a
  /// pas encore publié son identité (`heritee` faux) : `PATCH /identite`
  /// est réservé à l'admin de la mère (403 sinon). Un trésorier ou un
  /// responsable de culte lit seulement.
  bool get _modifiable {
    final identite = _identite;
    if (identite == null) {
      return false;
    }
    return context.read<AppState>().role == 'admin_eglise';
  }

  Future<void> _enregistrer() async {
    final identite = _identite;
    if (identite == null) return;
    final champs = <String, dynamic>{};
    for (final (cle, _, _) in _champs) {
      final saisi = _controleurs[cle]!.text.trim();
      if (saisi != (_valeur(identite, cle) ?? '')) {
        champs[cle] = saisi;
      }
    }
    final couleur = _controleurs['couleur_principale']!.text.trim();
    if (couleur != (identite.couleurPrincipale ?? '')) {
      champs['couleur_principale'] = couleur;
    }
    if (_statut != identite.statut) champs['statut'] = _statut;
    if (champs.isEmpty) {
      showSuccess(context, 'Aucune modification à enregistrer.');
      return;
    }
    setState(() => _enregistrement = true);
    try {
      await context.read<AppState>().api.patchIdentite(champs);
      if (!mounted) return;
      showSuccess(context, 'Identité enregistrée.');
      setState(_charger);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  /// Logo : même flux que « Mon église » (sélecteur, 25 Mo max,
  /// rognage, compression, envoi base64 par `uploadLogo`), puis
  /// Le téléversement enregistre déjà partout. Aucun PATCH
  /// redondant, identité rechargée après succès.
  Future<void> _changerLogo() async {
    final identite = _identite;
    if (identite == null || _logoEnvoi) return;
    final state = context.read<AppState>();
    try {
      final url = await choisirEtTeleverserLogo(
        context,
        api: state.api,
        churchId: identite.egliseId,
        envoyer: (base64) => state.changerLogoEglise(identite.egliseId, base64),
        onEnvoi: (envoi) {
          if (mounted) setState(() => _logoEnvoi = envoi);
        },
      );
      if (url == null || !mounted) return;
      showSuccess(context, 'Logo mis à jour partout.');
      setState(_charger);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _logoEnvoi = false);
    }
  }

  /// Copie un code dans le presse-papiers (même motif que
  /// « Mon église » : presse-papiers + confirmation).
  static Color? _couleurHex(String? hex) {
    final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex ?? '');
    if (m == null) return null;
    return Color(int.parse('FF${m.group(1)}', radix: 16));
  }

  Widget _champ(
    String cle,
    String label,
    bool modifiable, {
    int maxLines = 1,
    TextInputType? clavier,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          softWrap: true,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          key: Key('champ_$cle'),
          controller: _controleurs[cle],
          enabled: modifiable,
          maxLines: maxLines,
          keyboardType: clavier,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texte,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: PaletteEsc.blanc,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final modifiable = _identite != null && _modifiable;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar:
            widget.sansAppBar
                ? null
                : const AppBarMaquette(
                  automaticallyImplyLeading: false,
                  leadingWidth: 84,
                  leading: RetourMotMaquette(),
                  title: Text('Identité institutionnelle'),
                ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        floatingActionButton:
            modifiable
                ? Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).padding.bottom,
                  ),
                  child: BoutonFlottantMaquette(
                    tooltip:
                        _enregistrement ? 'Enregistrement…' : 'Enregistrer',
                    icone: 'check',
                    onPressed: _enregistrement ? null : _enregistrer,
                  ),
                )
                : null,
        body: FutureBuilder<IdentiteInstitutionnelle>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: PaletteEsc.bleu),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Identité non chargée.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => setState(_charger),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(200, 52),
                          backgroundColor: PaletteEsc.bleu,
                          foregroundColor: PaletteEsc.blanc,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Réessayer',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            final identite = snapshot.data!;
            final peutModifier = _modifiable;
            final couleur =
                _couleurHex(identite.couleurPrincipale) ?? PaletteEsc.bleu;
            final nom = (identite.nomOfficiel ?? identite.egliseNom).trim();
            final estCoteDIvoire =
                context.read<AppState>().church?.paysRapportIso == 'CI' ||
                (paysParNomOuIso(identite.pays)?.iso == 'CI');
            final initiale = nom.isEmpty ? 'E' : nom[0].toUpperCase();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                const Text(
                  'Statut',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentsMaquette(
                  libelles: const ['Brouillon', 'Publié'],
                  index: _statut == 'publié' ? 1 : 0,
                  onChanged:
                      peutModifier
                          ? (index) => setState(
                            () => _statut = index == 1 ? 'publié' : 'brouillon',
                          )
                          : (_) {},
                ),
                const SizedBox(height: 16),
                _section('Informations', [
                  for (final (cle, label, _) in _champs)
                    if (cle == 'ncc' && !estCoteDIvoire)
                      const SizedBox.shrink()
                    else if (cle == 'pays')
                      SelecteurPays(
                        iso:
                            paysParNomOuIso(_controleurs['pays']?.text)?.iso ??
                            context.read<AppState>().church?.paysRapportIso ??
                            'CI',
                        actif: peutModifier,
                        onChanged:
                            (p) => setState(
                              () => _controleurs['pays']!.text = p.nom,
                            ),
                      )
                    else
                      _champ(
                        cle,
                        label,
                        peutModifier,
                        maxLines: cle == 'description' ? 3 : 1,
                        clavier:
                            cle == 'email'
                                ? TextInputType.emailAddress
                                : cle == 'telephone'
                                ? TextInputType.phone
                                : cle == 'site_web'
                                ? TextInputType.url
                                : null,
                      ),
                ]),
                const SizedBox(height: 16),
                _section('Logo', [
                  Row(
                    children: [
                      if (identite.logoUrl != null &&
                          identite.logoUrl!.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.network(
                            resoudreUrlLogoEglise(
                              identite.logoUrl,
                              baseUrl: context.watch<AppState>().apiBaseUrl,
                            )!,
                            width: 48,
                            height: 48,
                            fit: BoxFit.contain,
                            errorBuilder:
                                (_, __, ___) => _avatarInitiale(initiale),
                          ),
                        )
                      else
                        _avatarInitiale(initiale),
                      const SizedBox(width: 12),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: couleur,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PaletteEsc.ligne),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          identite.couleurPrincipale ?? '',
                          softWrap: true,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _champ(
                    'couleur_principale',
                    'Couleur principale',
                    peutModifier,
                  ),
                  if (peutModifier)
                    OutlinedButton.icon(
                      onPressed: _logoEnvoi ? null : _changerLogo,
                      icon:
                          _logoEnvoi
                              ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                              : const Icon(Icons.image_outlined),
                      label: Text(
                        _logoEnvoi ? 'Envoi du logo…' : 'Changer le logo',
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: PaletteEsc.bleu,
                        side: const BorderSide(color: PaletteEsc.ligne),
                        backgroundColor: PaletteEsc.blanc,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ]),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _avatarInitiale(String initiale) => CircleAvatar(
    radius: 24,
    backgroundColor: PaletteEsc.bleu,
    child: Text(
      initiale,
      style: const TextStyle(fontSize: 20, color: Colors.white),
    ),
  );

  Widget _section(String titre, List<Widget> enfants) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < enfants.length; i++) ...[
            enfants[i],
            if (i < enfants.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
