import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../services/preferences_locales.dart';
import '../services/t12_strings.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

/// Langue et données smart, même écran mère tutelle fidèle Plateforme.
/// Sections compactes Langue Affichage Données Notifications.
/// Notifications, consentements serveur du membre seulement.
/// Aucun état inventé pour mère tutelle Plateforme.
class LangueDonneesScreen extends StatelessWidget {
  const LangueDonneesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesLocales>();
    final t = T12Strings(prefs.estAnglais);
    final estMembre = context.watch<AppState>().isMembre;
    Widget choixLangue(String code, String libelle, bool dernier) {
      final actif = prefs.langue == code;
      return LigneMaquette(
        titre: libelle,
        separateur: !dernier,
        fin:
            actif
                ? const IconeLucide(
                  nom: 'check',
                  taille: 22,
                  couleur: PaletteEsc.bleu,
                )
                : null,
        onTap: () => context.read<PreferencesLocales>().definirLangue(code),
      );
    }

    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(title: Text(t.langueEtDonnees)),
      body: ListView(
        // Bas dégagé pour la pilule du menu, contenu jamais caché.
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 104),
        children: [
          TitreSectionMaquette(titre: t.sectionLangue, haut: 4),
          ListeMaquette(
            enfants: [
              choixLangue('fr', t.francais, false),
              choixLangue('en', t.anglais, true),
            ],
          ),
          TitreSectionMaquette(titre: t.sectionAffichage, haut: 8),
          ListeMaquette(
            enfants: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: PaletteEsc.surface,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: IconeLucide(
                              nom: 'type',
                              taille: 22,
                              couleur: PaletteEsc.bleu,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          t.tailleTexte,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SegmentsMaquette(
                      libelles: [
                        for (final taille in TailleTexte.values)
                          t.nomTailleTexte(taille),
                      ],
                      index: prefs.tailleTexte.index,
                      onChanged:
                          (i) => context
                              .read<PreferencesLocales>()
                              .definirTailleTexte(TailleTexte.values[i]),
                    ),
                    const SizedBox(height: 12),
                    // Aperçu direct, nom de la taille non répété.
                    Row(
                      children: [
                        const IconeLucide(
                          nom: 'eye',
                          taille: 18,
                          couleur: PaletteEsc.texteSecondaire,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          t.apercuTexte,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16 * prefs.tailleTexte.facteur,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          TitreSectionMaquette(titre: t.sectionDonnees, haut: 8),
          ListeMaquette(
            enfants: [
              _LigneInterrupteur(
                icone: 'wifi-off',
                titre: t.modeEconomique,
                valeur: prefs.modeEconomique,
                separateur: false,
                onChanged:
                    (v) => context
                        .read<PreferencesLocales>()
                        .definirModeEconomique(v),
              ),
            ],
          ),
          if (estMembre) ...[
            TitreSectionMaquette(titre: t.sectionNotifications, haut: 8),
            _ConsentementsMembre(),
          ],
        ],
      ),
    );
  }
}

class _LigneInterrupteur extends StatelessWidget {
  final String? icone;
  final String titre;
  final bool valeur;
  final bool separateur;
  final ValueChanged<bool> onChanged;
  const _LigneInterrupteur({
    this.icone,
    required this.titre,
    required this.valeur,
    required this.onChanged,
    this.separateur = true,
  });

  @override
  Widget build(BuildContext context) {
    return LigneMaquette(
      icone: icone,
      titre: titre,
      separateur: separateur,
      fin: Switch(
        value: valeur,
        activeThumbColor: PaletteEsc.blanc,
        activeTrackColor: PaletteEsc.bleu,
        onChanged: onChanged,
      ),
      onTap: () => onChanged(!valeur),
    );
  }
}

class _ConsentementsMembre extends StatefulWidget {
  @override
  State<_ConsentementsMembre> createState() => _ConsentementsMembreState();
}

class _ConsentementsMembreState extends State<_ConsentementsMembre> {
  late Future<_Consentements> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Consentements> _load() async {
    final api = context.read<AppState>().api;
    final c = await api.getMesConsentements();
    return _Consentements(
      whatsapp: c.whatsapp,
      smsRepli: c.smsRepli,
      masques: c.evenementsVieMasques.toSet(),
      activitesNePasRappeler: c.activitesNePasRappeler,
    );
  }

  Future<void> _sauver(_Consentements c) async {
    final api = context.read<AppState>().api;
    await api.saveMesConsentements(
      whatsapp: c.whatsapp,
      smsRepli: c.smsRepli,
      activitesNePasRappeler: c.activitesNePasRappeler,
    );
    await api.masquerEvenementsVie(c.masques.toList());
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final t = T12Strings(context.watch<PreferencesLocales>().estAnglais);
    return FutureBuilder<_Consentements>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError || snapshot.data == null) {
          return AppError(
            message: t.erreurChargement,
            onRetry: () => setState(() => _future = _load()),
          );
        }
        final c = snapshot.data!;
        const types = ['anniversaire', 'mariage', 'conversion', 'bapteme'];
        return ListeMaquette(
          enfants: [
            _LigneInterrupteur(
              icone: 'message-circle',
              titre: t.consentementWhatsapp,
              valeur: c.whatsapp,
              onChanged: (v) async {
                setState(() => c.whatsapp = v);
                await _sauver(c);
                _snack(t.consentementsEnregistres);
              },
            ),
            _LigneInterrupteur(
              icone: 'phone',
              titre: t.consentementSms,
              valeur: c.smsRepli,
              onChanged: (v) async {
                setState(() => c.smsRepli = v);
                await _sauver(c);
                _snack(t.consentementsEnregistres);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
              child: Text(
                t.masquer,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
            _LigneInterrupteur(
              icone: 'calendar-days',
              titre: t.activites,
              valeur: c.activitesNePasRappeler,
              onChanged: (v) async {
                setState(() => c.activitesNePasRappeler = v);
                await _sauver(c);
                _snack(t.masquesEnregistres);
              },
            ),
            for (var i = 0; i < types.length; i++)
              _LigneInterrupteur(
                icone: switch (types[i]) {
                  'mariage' => 'heart',
                  'conversion' => 'sparkles',
                  'bapteme' => 'droplets',
                  _ => 'cake',
                },
                titre: switch (types[i]) {
                  'mariage' => t.mariage,
                  'conversion' => t.conversion,
                  'bapteme' => t.bapteme,
                  _ => t.anniversaire,
                },
                // Switch actif, événement masqué, pas de rappel.
                valeur: c.masques.contains(types[i]),
                separateur: i < types.length - 1,
                onChanged: (v) async {
                  setState(() {
                    if (v) {
                      c.masques.add(types[i]);
                    } else {
                      c.masques.remove(types[i]);
                    }
                  });
                  await _sauver(c);
                  _snack(t.masquesEnregistres);
                },
              ),
          ],
        );
      },
    );
  }
}

class _Consentements {
  bool whatsapp;
  bool smsRepli;
  Set<String> masques;
  bool activitesNePasRappeler;

  _Consentements({
    required this.whatsapp,
    required this.smsRepli,
    required this.masques,
    required this.activitesNePasRappeler,
  });
}
