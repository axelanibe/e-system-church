import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../utils/organes_eglise.dart';
import '../utils/villes_pays.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/devise_verrouillee_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../widgets/church_avatar.dart';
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
  bool _prefereReduit = false;
  String _modele = 'generique';
  bool _envoi = false;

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
    _paysIso = eglise?.paysIso ?? 'CI';
    _prefereReduit = eglise?.prefereTempleReduit ?? false;
    _modele = RapportVerrouilleMaquette.codeModelePourPays(_paysIso);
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
            child: TextButton(
              onPressed: eglise == null
                  ? null
                  : () async {
                      await choisirEtTeleverserLogo(
                        context,
                        api: context.read<AppState>().api,
                        churchId: eglise.id,
                      );
                      if (context.mounted) {
                        await context.read<AppState>().refreshMe();
                      }
                    },
              child: const Text('Choisir le logo'),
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
                color: templeLong
                    ? PaletteEsc.rouge
                    : PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          if (templeLong) ...[
            const SizedBox(height: 8),
            const Text(
              'Au-delà de 24 caractères, choisissez le nom court affiché.',
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Abréviation')),
                ButtonSegment(value: true, label: Text('Temple réduit')),
              ],
              selected: {_prefereReduit},
              onSelectionChanged: (v) =>
                  setState(() => _prefereReduit = v.first),
            ),
            const SizedBox(height: 16),
            ChampEsc(controller: _reduit, libelle: 'Temple réduit'),
            const SizedBox(height: 8),
            Text(
              'Aperçu temple réduit : ${_reduit.text.trim().isEmpty ? 'à saisir' : _reduit.text.trim()}',
            ),
            const SizedBox(height: 16),
            ChampEsc(controller: _abreviation, libelle: 'Abréviation'),
            const SizedBox(height: 8),
            Text(
              'Aperçu abréviation : ${_abreviation.text.trim().isEmpty ? 'à saisir' : _abreviation.text.trim()}',
            ),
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
          const Text(
            'Pays',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Autocomplete<IndicatifPays>(
            initialValue: TextEditingValue(text: indicatifParIso(_paysIso).nom),
            displayStringForOption: (p) => p.nom,
            optionsBuilder: (v) {
              final q = v.text.toLowerCase();
              return indicatifsPays.where(
                (p) => p.nom.toLowerCase().contains(q),
              );
            },
            onSelected: (p) => setState(() {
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
              final q = v.text.toLowerCase();
              return villesPourPays(_paysIso)
                  .where((ville) => ville.toLowerCase().contains(q));
            },
            onSelected: (ville) => _commune.text = ville,
            fieldViewBuilder: (context, controller, focus, onSubmit) =>
                TextField(
                  controller: controller,
                  focusNode: focus,
                  onChanged: (v) => _commune.text = v,
                  decoration: const InputDecoration(
                    hintText: 'Rechercher ou saisir librement la commune',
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
          RapportVerrouilleMaquette(paysIso: _paysIso),
          const SizedBox(height: 8),
          const Text(
            'Préparation seulement. Dépôt sur le portail officiel par l’église. Le pays d’inscription décide du modèle, les données finances ne changent pas.',
            style: TextStyle(fontSize: 13, color: PaletteEsc.texteSecondaire),
          ),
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
