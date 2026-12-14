import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/finances.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'finances_screen.dart';

/// Ancien écran Cotisations, lot 4. Débranché, il redirige vers
/// la section Cotisations des finances unifiées.
class CotisationsAdminScreen extends StatelessWidget {
  const CotisationsAdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FinancesScreen(sectionInitiale: 1, afficheRetour: true);
  }
}

/// Section Cotisations des finances unifiées, lot 4. Montant
/// fixé par l'église, suivi payé et reste par membre pour la
/// période, calculé par le serveur depuis les contributions
/// confirmées de type cotisation, pas de double comptabilité.
/// Le plus du haut saisit une cotisation. Lecture seule, aucune
/// modification de configuration.
class ContenuCotisations extends StatefulWidget {
  final ValueNotifier<int>? signalRafraichir;

  const ContenuCotisations({super.key, this.signalRafraichir});

  @override
  State<ContenuCotisations> createState() => _ContenuCotisationsState();
}

class _ContenuCotisationsState extends State<ContenuCotisations> {
  late Future<SuiviCotisations> _future;
  String? _periode;

  @override
  void initState() {
    super.initState();
    _future = _charger();
    widget.signalRafraichir?.addListener(_surRafraichir);
  }

  @override
  void dispose() {
    widget.signalRafraichir?.removeListener(_surRafraichir);
    super.dispose();
  }

  void _surRafraichir() {
    if (mounted) _refresh();
  }

  Future<SuiviCotisations> _charger() =>
      context.read<AppState>().api.getCotisationsSuivi(periode: _periode);

  void _refresh() => setState(() => _future = _charger());

  void _periodePrecedente(String periodeActuelle, bool annuelle) {
    setState(() {
      _periode =
          annuelle
              ? anneePrecedente(periodeActuelle)
              : moisPrecedent(periodeActuelle);
      _future = _charger();
    });
  }

  void _periodeSuivante(String periodeActuelle, bool annuelle) {
    setState(() {
      _periode =
          annuelle
              ? anneeSuivante(periodeActuelle)
              : moisSuivant(periodeActuelle);
      _future = _charger();
    });
  }

  Future<void> _modifierConfig(CotisationConfig? actuelle) async {
    final montantController = TextEditingController(
      text: actuelle == null ? '' : '${actuelle.montantFcfa}',
    );
    var periodicite = actuelle?.periodicite ?? 'mensuelle';
    var actif = actuelle?.actif ?? true;
    final formKey = GlobalKey<FormState>();
    final enregistre = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: Text(
                    actuelle == null
                        ? 'Fixer la cotisation'
                        : 'Modifier la cotisation',
                  ),
                  content: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: montantController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 16),
                          decoration: const InputDecoration(
                            labelText: 'Montant (FCFA) *',
                          ),
                          validator: (v) {
                            final montant = int.tryParse(v?.trim() ?? '');
                            if (montant == null || montant <= 0) {
                              return 'Montant invalide.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: periodicite,
                          decoration: const InputDecoration(
                            labelText: 'Périodicité',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'mensuelle',
                              child: Text('Mensuelle'),
                            ),
                            DropdownMenuItem(
                              value: 'annuelle',
                              child: Text('Annuelle'),
                            ),
                          ],
                          onChanged:
                              (v) => setDialogState(
                                () => periodicite = v ?? 'mensuelle',
                              ),
                        ),
                        SwitchListTile(
                          title: const Text('Cotisation active'),
                          value: actif,
                          onChanged: (v) => setDialogState(() => actif = v),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        try {
                          await context
                              .read<AppState>()
                              .api
                              .saveCotisationsConfig(
                                montantFcfa: int.parse(
                                  montantController.text.trim(),
                                ),
                                periodicite: periodicite,
                                actif: actif,
                              );
                          if (context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        } catch (e) {
                          if (context.mounted) showApiError(context, e);
                        }
                      },
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    montantController.dispose();
    if (enregistre == true && mounted) {
      setState(() => _periode = null);
      _refresh();
      showSuccess(context, 'Cotisation enregistrée.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.canReadFinances) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: EtatVideEsc(
            message: 'Votre rôle ne donne pas accès aux finances de l’église.',
          ),
        ),
      );
    }
    return FutureBuilder<SuiviCotisations>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        final suivi = snapshot.data!;
        final config = suivi.config;
        final annuelle = config?.periodicite == 'annuelle';
        final periode = suivi.periode;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              BlocGrisEsc(
                enfant: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Montant fixé par l’église',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (config == null)
                      const Text(
                        'Aucune cotisation configurée.',
                        style: TextStyle(fontSize: 16),
                      )
                    else ...[
                      NomUneLigne(
                        texte: formatMontant(config.montantFcfa, state.devise),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Par membre, ${config.periodiciteLabel.toLowerCase()}'
                        '${config.actif ? '' : ' · inactive'}',
                        style: const TextStyle(
                          fontSize: 15,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Chaque cotisation reçue produira un reçu numéroté.',
                      style: TextStyle(
                        fontSize: 14,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              if (state.canManageFinances) ...[
                const SizedBox(height: 12),
                BoutonSecondaireEsc(
                  label: config == null ? 'Fixer le montant' : 'Modifier',
                  onPressed: () => _modifierConfig(config),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  BoutonRondGris(
                    icone: 'minus',
                    libelle: 'Précédent',
                    tooltip: 'Période précédente',
                    onPressed: () => _periodePrecedente(periode, annuelle),
                  ),
                  Expanded(
                    child: NomUneLigne(
                      texte: annuelle ? periode : libellePeriodeMois(periode),
                      alignment: Alignment.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  BoutonRondGris(
                    icone: 'plus',
                    libelle: 'Suivant',
                    tooltip: 'Période suivante',
                    onPressed: () => _periodeSuivante(periode, annuelle),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ChiffresEsc(
                chiffres: [
                  (
                    valeur: formatMontant(
                      suivi.totaux.totalDuFcfa,
                      state.devise,
                    ),
                    libelle: 'Total dû',
                    onTap: null,
                  ),
                  (
                    valeur: formatMontant(
                      suivi.totaux.totalPayeFcfa,
                      state.devise,
                    ),
                    libelle: 'Total payé',
                    onTap: null,
                  ),
                  (
                    valeur: formatMontant(
                      suivi.totaux.totalResteFcfa,
                      state.devise,
                    ),
                    libelle: 'Reste à payer',
                    onTap: null,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${pluriel(suivi.totaux.membresPayes, 'membre payé', 'membres payés')} '
                'sur ${suivi.totaux.membresTotal}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              if (!suivi.configAbsente) ...[
                const TitreSectionEsc(titre: 'Par membre'),
                if (suivi.membres.isEmpty)
                  const EtatVideEsc(
                    message: 'Aucun membre actif pour cette période.',
                  )
                else ...[
                  CompteLignesEsc(
                    texte: pluriel(suivi.membres.length, 'membre'),
                  ),
                  for (final ligne in suivi.membres)
                    LigneCotisationTile(ligne: ligne, devise: state.devise),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Une ligne du suivi des cotisations, nom entier sur une
/// ligne, dû, payé, reste et statut en pastille grise.
class LigneCotisationTile extends StatelessWidget {
  final LigneCotisation ligne;
  final String devise;

  const LigneCotisationTile({
    super.key,
    required this.ligne,
    required this.devise,
  });

  @override
  Widget build(BuildContext context) {
    return LigneValeurEsc(
      icone: 'hand-coins',
      titre: ligne.membreNom,
      sousTitre: [
        if (ligne.membreMatricule != null) ligne.membreMatricule!,
        'Dû : ${formatMontant(ligne.montantDuFcfa, devise)}',
        'Payé : ${formatMontant(ligne.montantPayeFcfa, devise)}',
        'Reste : ${formatMontant(ligne.resteFcfa, devise)}',
      ].join(' · '),
      statut: ligne.statutLabel,
      statutAlerte: ligne.statut == 'impayee',
    );
  }
}
