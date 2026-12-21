import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/organes_eglise.dart';
import '../utils/villes_pays.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/devise_verrouillee_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../widgets/church_avatar.dart';
import '../widgets/drapeau_pays.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/flux_logo.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../widgets/tutelle_identite_esc.dart';
import '../widgets/vitrine_esc.dart';

/// Identité du temple, écran complet. Logo, nom complet, temple,
/// commune, pays, aperçu immédiat, compteur 24. Au-delà, choix
/// temple réduit ou abréviation, aperçu des deux, abréviation
/// par défaut. Pays détermine devise et modèle financier
/// verrouillés, aucun choix libre. Données finances inchangées.
class IdentiteTempleScreen extends StatefulWidget {
  const IdentiteTempleScreen({super.key});
  @override
  State<IdentiteTempleScreen> createState() => _IdentiteTempleScreenState();
}

class _IdentiteTempleScreenState extends State<IdentiteTempleScreen> {
  late final TextEditingController _nom;
  late final TextEditingController _temple;
  late final TextEditingController _reduit;
  late final TextEditingController _abreviation;
  late final TextEditingController _commune;
  String _paysIso = 'CI';

  /// Pays de facturation, section séparée du pays du temple.
  /// Changé seulement après confirmation avec date d'effet,
  /// par `changerPaysFacturation`, jamais par Enregistrer.
  String _paysFacturationIso = 'CI';
  DateTime? _paysFacturationDate;
  bool _facturationEnvoi = false;

  /// Force la reconstruction du sélecteur facturation après
  /// annulation, échec ou succès, texte revenu à la valeur réelle.
  int _facturationVersion = 0;
  bool _prefereReduit = false;
  String _modele = 'generique';
  bool _envoi = false;
  bool _logoEnvoi = false;

  @override
  void initState() {
    super.initState();
    final eglise = context.read<AppState>().church;
    _nom = TextEditingController(text: eglise?.name ?? '');
    _temple = TextEditingController(text: eglise?.nomTemple ?? '');
    _reduit = TextEditingController(text: eglise?.templeReduit ?? '');
    _abreviation = TextEditingController(text: eglise?.abreviation ?? '');
    _commune = TextEditingController(
      text: eglise?.commune ?? eglise?.city ?? '',
    );
    _paysIso = eglise?.paysRapportIso ?? 'CI';
    _paysFacturationIso =
        eglise?.paysFacturationIso ?? eglise?.paysRapportIso ?? 'CI';
    _paysFacturationDate = eglise?.paysFacturationDate;
    _prefereReduit = eglise?.prefereTempleReduit ?? false;
    _modele = RapportVerrouilleMaquette.codeModelePourPays(
      _paysIso,
      eglise?.modeleFinancier,
    );
    for (final c in [_nom, _temple, _reduit, _abreviation]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_nom, _temple, _reduit, _abreviation, _commune]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _nomAffiche => nomAfficheEglise(
    nomComplet: _nom.text.trim(),
    nomTemple: _temple.text.trim(),
    templeReduit: _reduit.text.trim(),
    abreviation: _abreviation.text.trim(),
    prefereTempleReduit: _prefereReduit,
  );

  Future<void> _changerLogo() async {
    final state = context.read<AppState>();
    final eglise = state.church;
    if (eglise == null || _logoEnvoi) return;
    if (state.role != 'admin_eglise') {
      showApiError(context, 'Logo réservé à l’admin de cette église.');
      return;
    }
    try {
      final url = await choisirEtTeleverserLogo(
        context,
        api: state.api,
        churchId: eglise.id,
        envoyer: (base64) => state.changerLogoEglise(eglise.id, base64),
        onEnvoi: (envoi) {
          if (mounted) setState(() => _logoEnvoi = envoi);
        },
      );
      if (url != null && mounted) {
        showSuccess(context, 'Logo mis à jour partout.');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _logoEnvoi = false);
    }
  }

  Future<void> _enregistrer() async {
    final state = context.read<AppState>();
    final eglise = state.church;
    if (eglise == null || _envoi) return;
    if (_nom.text.trim().length < 2) {
      showApiError(context, 'Nom complet obligatoire.');
      return;
    }
    setState(() => _envoi = true);
    try {
      await state.api.updateProfil(
        churchId: eglise.id,
        name: _nom.text.trim(),
        nomTemple: _temple.text.trim(),
        templeReduit: _reduit.text.trim(),
        abreviation: _abreviation.text.trim(),
        commune: _commune.text.trim(),
        city: _commune.text.trim().isEmpty ? null : _commune.text.trim(),
        paysIso: _paysIso,
        country: indicatifParIso(_paysIso).nom,
        prefereTempleReduit: _prefereReduit,
        modeleFinancier: _modele,
        // Devise verrouillée par le pays, jamais saisie librement.
        devise: DeviseVerrouilleeMaquette.pourPays(_paysIso)?.libelle,
      );
      await state.refreshMe();
      if (mounted) showSuccess(context, 'Identité enregistrée.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  /// Confirmation avant tout appel API. Date d'effet affichée et
  /// modifiable dans le dialogue, aujourd'hui par défaut.
  /// Renvoie la date confirmée, null si annulé.
  Future<DateTime?> _confirmerPaysFacturation(IndicatifPays pays) async {
    var dateEffet = DateTime.now();
    dateEffet = DateTime(dateEffet.year, dateEffet.month, dateEffet.day);
    return showDialog<DateTime>(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (dialogContext, setDialogState) => AlertDialog(
                  title: const Text(
                    'Pays de facturation',
                    style: TextStyle(fontSize: 17),
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          DrapeauPays(iso: pays.iso, largeur: 30),
                          const SizedBox(width: 10),
                          Text(
                            pays.nom,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Date d’effet',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () async {
                          final choisie = await showDatePicker(
                            context: dialogContext,
                            initialDate: dateEffet,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (choisie != null) {
                            setDialogState(() => dateEffet = choisie);
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 48),
                          alignment: Alignment.centerLeft,
                        ),
                        child: Text(formatDateSeule(dateEffet)),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          () => Navigator.of(dialogContext).pop(dateEffet),
                      child: const Text('Confirmer'),
                    ),
                  ],
                ),
          ),
    );
  }

  Future<void> _changerPaysFacturation(IndicatifPays pays) async {
    final state = context.read<AppState>();
    final eglise = state.church;
    // Annexe, lecture seule. Même pays, rien à confirmer.
    if (eglise == null ||
        eglise.parentChurchId != null ||
        pays.iso == _paysFacturationIso ||
        _facturationEnvoi) {
      setState(() => _facturationVersion++);
      return;
    }
    final dateEffet = await _confirmerPaysFacturation(pays);
    if (!mounted) return;
    if (dateEffet == null) {
      setState(() => _facturationVersion++);
      return;
    }
    setState(() => _facturationEnvoi = true);
    try {
      final maj = await state.api.changerPaysFacturation(
        churchId: eglise.id,
        paysFacturationIso: pays.iso,
        dateEffet: dateEffet,
      );
      if (!mounted) return;
      setState(() {
        _paysFacturationIso = maj.paysFacturationIso ?? pays.iso;
        _paysFacturationDate = maj.paysFacturationDate ?? dateEffet;
        _facturationVersion++;
      });
      await state.refreshMe();
      if (mounted) showSuccess(context, 'Pays de facturation enregistré.');
    } catch (e) {
      if (mounted) {
        setState(() => _facturationVersion++);
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _facturationEnvoi = false);
    }
  }

  /// Section séparée, sélecteur propre. Annexe, lecture seule,
  /// valeur de l'église mère affichée, aucun geste possible.
  Widget _sectionPaysFacturation() {
    final eglise = context.read<AppState>().church;
    final annexe = eglise?.parentChurchId != null;
    final pays = indicatifParIso(_paysFacturationIso);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (annexe) ...[
          const Text(
            'Pays de facturation',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          BlocGrisEsc(
            enfant: Row(
              children: [
                DrapeauPays(iso: pays.iso, largeur: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(pays.nom, style: const TextStyle(fontSize: 16)),
                ),
                const Icon(Icons.lock_outline, size: 20),
              ],
            ),
          ),
        ] else
          SelecteurPays(
            libelle: 'Pays de facturation',
            iso: _paysFacturationIso,
            actif: !_facturationEnvoi,
            onChanged: _changerPaysFacturation,
          ),
        if (_paysFacturationDate != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Depuis le ${formatDateSeule(_paysFacturationDate)}',
              style: const TextStyle(
                fontSize: 13.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
        if (annexe)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Défini par l’église mère.',
              style: TextStyle(
                fontSize: 13.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final eglise = context.watch<AppState>().church;
    final templeLong = _temple.text.trim().length > 24;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Identité du temple'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        children: [
          Center(child: ChurchAvatar(church: eglise, radius: 40)),
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: eglise == null || _logoEnvoi ? null : _changerLogo,
              icon:
                  _logoEnvoi
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.image_outlined),
              label: Text(_logoEnvoi ? 'Envoi du logo…' : 'Choisir le logo'),
            ),
          ),
          ChampEsc(controller: _nom, libelle: 'Nom complet de l’église'),
          const SizedBox(height: 16),
          ChampEsc(controller: _temple, libelle: 'Nom du temple'),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_temple.text.trim().length} / 24',
              style: TextStyle(
                fontSize: 13,
                color:
                    templeLong ? PaletteEsc.rouge : PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          if (templeLong) ...[
            const SizedBox(height: 8),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Abréviation')),
                ButtonSegment(value: true, label: Text('Temple réduit')),
              ],
              selected: {_prefereReduit},
              onSelectionChanged:
                  (v) => setState(() => _prefereReduit = v.first),
            ),
            const SizedBox(height: 16),
            ChampEsc(controller: _reduit, libelle: 'Temple réduit'),
            const SizedBox(height: 8),
            const SizedBox(height: 16),
            ChampEsc(controller: _abreviation, libelle: 'Abréviation'),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 20),
          const TitreSectionEsc(titre: 'Aperçu'),
          BlocGrisEsc(
            enfant: Row(
              children: [
                LogoEgliseEntete(church: eglise, taille: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: NomUneLigne(
                    texte: _nomAffiche,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SelecteurPays(
            iso: _paysIso,
            onChanged:
                (p) => setState(() {
                  _paysIso = p.iso;
                  _modele = RapportVerrouilleMaquette.codeModelePourPays(p.iso);
                }),
          ),
          const SizedBox(height: 16),
          const Text(
            'Commune',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _commune.text),
            optionsBuilder: (v) {
              final q = normaliserRecherchePays(v.text);
              return villesPourPays(_paysIso).where(
                (ville) =>
                    q.isEmpty || normaliserRecherchePays(ville).contains(q),
              );
            },
            optionsViewBuilder: (context, onSelected, options) {
              final largeur = MediaQuery.sizeOf(context).width - 28;
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4,
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(14),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: 280,
                      maxWidth: largeur,
                    ),
                    child: SizedBox(
                      width: largeur,
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: options.length,
                        itemBuilder: (context, i) {
                          final ville = options.elementAt(i);
                          return ListTile(
                            minTileHeight: 48,
                            title: Text(
                              ville,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                color: PaletteEsc.texte,
                              ),
                            ),
                            onTap: () => onSelected(ville),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
            onSelected: (ville) => _commune.text = ville,
            fieldViewBuilder:
                (context, controller, focus, onSubmit) => TextField(
                  controller: controller,
                  focusNode: focus,
                  onChanged: (v) => _commune.text = v,
                  style: const TextStyle(fontSize: 16, color: PaletteEsc.texte),
                  decoration: const InputDecoration(
                    hintText: 'Rechercher',
                    floatingLabelBehavior: FloatingLabelBehavior.never,
                  ),
                ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Devise',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          DeviseVerrouilleeLigneMaquette(paysIso: _paysIso),
          const SizedBox(height: 20),
          const Text(
            'Modèle de rapport',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          RapportVerrouilleMaquette(paysIso: _paysIso, modeleCode: _modele),
          const SizedBox(height: 8),
          const SizedBox(height: 20),
          _sectionPaysFacturation(),
          const SizedBox(height: 8),
          const TutelleIdentiteEsc(),
        ],
      ),
      bottomNavigationBar: BoutonPrincipalBas(
        label: _envoi ? 'Enregistrement…' : 'Enregistrer',
        onPressed: _envoi ? null : _enregistrer,
      ),
    );
  }
}
