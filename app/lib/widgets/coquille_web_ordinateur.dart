import 'package:flutter/material.dart';

import '../config/icones_lucide.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';

/// Dispositions web validées. Ordinateur référence complète,
/// tablette et téléphone adaptations sans fonction perdue.
enum DispositionWeb { ordinateur, petitOrdinateur, tablette, telephone }

DispositionWeb dispositionWeb(double largeur) {
  if (largeur >= 1280) return DispositionWeb.ordinateur;
  if (largeur >= 1024) return DispositionWeb.petitOrdinateur;
  if (largeur >= 700) return DispositionWeb.tablette;
  return DispositionWeb.telephone;
}

extension DispositionWebMesures on DispositionWeb {
  bool get ordinateur =>
      this == DispositionWeb.ordinateur ||
      this == DispositionWeb.petitOrdinateur;
  double get navigation => switch (this) {
    DispositionWeb.ordinateur => 248,
    DispositionWeb.petitOrdinateur => 216,
    DispositionWeb.tablette => 84,
    DispositionWeb.telephone => 0,
  };
  double get rail => switch (this) {
    DispositionWeb.ordinateur => 320,
    DispositionWeb.petitOrdinateur => 280,
    _ => 0,
  };
}

class DestinationWeb {
  const DestinationWeb({
    required this.index,
    required this.icone,
    required this.libelle,
    this.badge = 0,
  });

  final int index;
  final String icone;
  final String libelle;
  final int badge;
}

enum EtatCompteursWeb { chargement, succes, erreur }

class IndicateurWeb {
  const IndicateurWeb({
    required this.icone,
    required this.valeur,
    required this.libelle,
    this.etat = EtatCompteursWeb.succes,
  });
  final String icone;
  final String valeur;
  final String libelle;
  final EtatCompteursWeb etat;
}

class ActionRailWeb {
  const ActionRailWeb({
    required this.icone,
    required this.libelle,
    required this.onTap,
    this.detail,
    this.badge = 0,
    this.principale = false,
    this.raisonDesactivee,
  });

  final String icone;
  final String libelle;
  final String? detail;
  final VoidCallback? onTap;
  final int badge;
  final bool principale;
  final String? raisonDesactivee;
}

/// Coquille web ordinateur base. Navigation gauche, centre,
/// rail droit priorités. Tablette icônes 84 et actions deux
/// colonnes au-dessus du centre. Téléphone centre seul, pilule
/// basse gardée par l'écran appelant.
class CoquilleWebOrdinateur extends StatelessWidget {
  const CoquilleWebOrdinateur({
    super.key,
    required this.disposition,
    required this.nomOrganisation,
    required this.typeOrganisation,
    required this.nomMembre,
    required this.destinations,
    required this.indexActif,
    required this.onDestination,
    required this.actions,
    required this.centre,
    this.indicateurs = const [],
    this.onRecherche,
    this.logoUrl,
    this.logoBaseUrl,
    this.photoMembreUrl,
    this.notifications = 0,
    this.onLogo,
    this.onChanger,
    this.onNotifications,
    this.onQr,
    this.etatCompteurs = EtatCompteursWeb.succes,
    this.onReessayerCompteurs,
  });

  final DispositionWeb disposition;
  final String nomOrganisation;
  final String typeOrganisation;
  final String nomMembre;
  final List<DestinationWeb> destinations;
  final int indexActif;
  final ValueChanged<int> onDestination;
  final List<ActionRailWeb> actions;
  final List<IndicateurWeb> indicateurs;
  final VoidCallback? onRecherche;
  final Widget centre;
  final String? logoUrl;
  final String? logoBaseUrl;
  final String? photoMembreUrl;
  final int notifications;
  final VoidCallback? onLogo;
  final VoidCallback? onChanger;
  final VoidCallback? onNotifications;
  final VoidCallback? onQr;
  final EtatCompteursWeb etatCompteurs;
  final VoidCallback? onReessayerCompteurs;

  @override
  Widget build(BuildContext context) {
    if (disposition == DispositionWeb.telephone) return centre;
    return Column(
      key: const Key('coquille-web-ordinateur'),
      children: [
        _barreHaute(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _navigation(context),
              Expanded(
                child: disposition == DispositionWeb.tablette
                    ? Column(
                        children: [
                          _actionsTablette(),
                          Expanded(child: centre),
                        ],
                      )
                    : centre,
              ),
              if (disposition.ordinateur) _rail(),
            ],
          ),
        ),
        _piedEtat(),
      ],
    );
  }

  String get _destinationActive {
    for (final d in destinations) {
      if (d.index == indexActif) return d.libelle;
    }
    return typeOrganisation;
  }

  Widget _barreHaute() {
    return Container(
      key: const Key('barre-haute-web'),
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border(bottom: BorderSide(color: MaquetteTokens.ligne)),
      ),
      child: Row(
        children: [
          Text(
            _destinationActive,
            style: MaquetteTokens.texte(taille: 16, poids: FontWeight.w800),
          ),
          const SizedBox(width: 12),
          Text(
            nomOrganisation,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MaquetteTokens.texte(
              taille: 13,
              couleur: MaquetteTokens.gris,
            ),
          ),
          const Spacer(),
          if (onRecherche != null)
            OutlinedButton.icon(
              key: const ValueKey('recherche-web-ordinateur'),
              onPressed: onRecherche,
              icon: const IconeLucide(
                nom: 'search',
                taille: 18,
                couleur: MaquetteTokens.bleu,
              ),
              label: const Text('Rechercher'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                foregroundColor: MaquetteTokens.bleu,
                side: const BorderSide(color: MaquetteTokens.ligne),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _piedEtat() {
    return Container(
      key: const Key('pied-etat-web'),
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border(top: BorderSide(color: MaquetteTokens.ligne)),
      ),
      child: Row(
        children: [
          Text(
            typeOrganisation,
            style: MaquetteTokens.texte(
              taille: 12,
              couleur: MaquetteTokens.gris,
            ),
          ),
          const Spacer(),
          if (etatCompteurs == EtatCompteursWeb.chargement) ...[
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            switch (etatCompteurs) {
              EtatCompteursWeb.chargement => 'Compteurs en chargement',
              EtatCompteursWeb.succes => 'Compteurs à jour',
              EtatCompteursWeb.erreur => 'Compteurs indisponibles',
            },
            key: const Key('etat-compteurs-web'),
            style: MaquetteTokens.texte(
              taille: 12,
              poids: FontWeight.w700,
              couleur: etatCompteurs == EtatCompteursWeb.erreur
                  ? const Color(0xFFB3261E)
                  : MaquetteTokens.bleu,
            ),
          ),
          if (etatCompteurs == EtatCompteursWeb.erreur &&
              onReessayerCompteurs != null)
            TextButton(
              key: const Key('reessayer-compteurs-web'),
              onPressed: onReessayerCompteurs,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Réessayer'),
            ),
        ],
      ),
    );
  }

  Widget _indicateurs({bool deuxColonnes = false}) {
    if (indicateurs.isEmpty) return const SizedBox.shrink();
    final cartes = [
      for (final i in indicateurs)
        Container(
          key: ValueKey('indicateur-web-${i.libelle}'),
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: MaquetteTokens.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              IconeLucide(
                nom: i.icone,
                taille: 22,
                couleur: MaquetteTokens.bleu,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      switch (i.etat) {
                        EtatCompteursWeb.chargement => '…',
                        EtatCompteursWeb.succes => i.valeur,
                        EtatCompteursWeb.erreur => '—',
                      },
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(
                        taille: 18,
                        poids: FontWeight.w800,
                      ),
                    ),
                    Text(
                      i.etat == EtatCompteursWeb.erreur
                          ? '${i.libelle} indisponible'
                          : i.libelle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(
                        taille: 12,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ];
    if (!deuxColonnes) {
      return Column(
        children: [
          for (final c in cartes) ...[c, const SizedBox(height: 8)],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, contraintes) {
        final largeur = (contraintes.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in cartes) SizedBox(width: largeur, child: c),
          ],
        );
      },
    );
  }

  Widget _navigation(BuildContext context) {
    final tablette = disposition == DispositionWeb.tablette;
    return Container(
      key: Key(tablette ? 'nav-tablette-84' : 'nav-web-ordinateur'),
      width: disposition.navigation,
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border(right: BorderSide(color: MaquetteTokens.ligne)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                tablette ? 10 : 16,
                14,
                tablette ? 10 : 16,
                12,
              ),
              child: Row(
                mainAxisAlignment: tablette
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  LogoAccueilMaquette(
                    key: const ValueKey('logo-web-ordinateur'),
                    onTap: onLogo,
                    child: MaquetteLogoEglise(
                      logoUrl: logoUrl,
                      baseUrl: logoBaseUrl,
                      taille: 44,
                    ),
                  ),
                  if (!tablette) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nomOrganisation,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 15,
                              poids: FontWeight.w800,
                            ),
                          ),
                          Text(
                            typeOrganisation,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 12.5,
                              couleur: MaquetteTokens.gris,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: MaquetteTokens.ligne),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  tablette ? 10 : 12,
                  12,
                  tablette ? 10 : 12,
                  12,
                ),
                children: [
                  for (final destination in destinations)
                    _destination(destination, tablette: tablette),
                ],
              ),
            ),
            _bandeMembre(tablette: tablette),
          ],
        ),
      ),
    );
  }

  Widget _destination(DestinationWeb destination, {required bool tablette}) {
    final actif = destination.index == indexActif;
    final contenu = Container(
      height: 48,
      margin: const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.symmetric(horizontal: tablette ? 0 : 12),
      decoration: BoxDecoration(
        color: actif
            ? MaquetteTokens.bleu.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: tablette
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconeLucide(
                nom: destination.icone,
                taille: 23,
                couleur: actif ? MaquetteTokens.bleu : MaquetteTokens.gris,
              ),
              if (destination.badge > 0)
                Positioned(
                  top: -8,
                  right: -12,
                  child: MaquettePastille(valeur: destination.badge),
                ),
            ],
          ),
          if (!tablette) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                destination.libelle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MaquetteTokens.texte(
                  taille: 14.5,
                  poids: actif ? FontWeight.w800 : FontWeight.w600,
                  couleur: actif ? MaquetteTokens.bleu : MaquetteTokens.encre,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: actif,
      label: destination.badge > 0
          ? '${destination.libelle}, ${maquetteBadge(destination.badge)}'
          : destination.libelle,
      child: Tooltip(
        message: destination.libelle,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('destination-web-${destination.libelle}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => onDestination(destination.index),
            child: contenu,
          ),
        ),
      ),
    );
  }

  Widget _bandeMembre({required bool tablette}) {
    if (tablette) {
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: MaquetteTokens.ligne)),
        ),
        child: Column(
          children: [
            MaquetteAvatar(
              nom: nomMembre,
              photoUrl: photoMembreUrl,
              taille: 40,
            ),
            const SizedBox(height: 8),
            _boutonIcone('refresh-cw', 'Changer', onChanger),
            _boutonIcone(
              'bell',
              'Notifications',
              onNotifications,
              badge: notifications,
            ),
            _boutonIcone('qr-code', 'Carte QR', onQr),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: MaquetteTokens.ligne)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              MaquetteAvatar(
                nom: nomMembre,
                photoUrl: photoMembreUrl,
                taille: 40,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  nomMembre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MaquetteTokens.texte(
                    taille: 14,
                    poids: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    key: const ValueKey('changer-organisation-web'),
                    onPressed: onChanger,
                    icon: const IconeLucide(
                      nom: 'refresh-cw',
                      taille: 19,
                      couleur: MaquetteTokens.bleu,
                    ),
                    label: const Text('Changer', maxLines: 1, softWrap: false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: MaquetteTokens.bleu,
                      side: const BorderSide(color: MaquetteTokens.ligne),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _boutonIcone(
                'bell',
                'Notifications',
                onNotifications,
                badge: notifications,
              ),
              _boutonIcone('qr-code', 'Carte QR', onQr),
            ],
          ),
        ],
      ),
    );
  }

  Widget _boutonIcone(
    String icone,
    String libelle,
    VoidCallback? onTap, {
    int badge = 0,
  }) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: badge > 0 ? '$libelle, ${maquetteBadge(badge)}' : libelle,
      child: Tooltip(
        message: libelle,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: MaquetteTokens.surface,
                shape: const CircleBorder(),
                child: InkWell(
                  key: ValueKey('action-membre-$libelle'),
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: Center(
                    child: IconeLucide(
                      nom: icone,
                      taille: 21,
                      couleur: onTap == null
                          ? MaquetteTokens.gris
                          : MaquetteTokens.encre,
                    ),
                  ),
                ),
              ),
              if (badge > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: MaquettePastille(valeur: badge),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rail() {
    return Container(
      key: const Key('rail-web-ordinateur'),
      width: disposition.rail,
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border(left: BorderSide(color: MaquetteTokens.ligne)),
      ),
      child: SafeArea(
        left: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          children: [
            Text(
              'Priorités',
              style: MaquetteTokens.texte(taille: 18, poids: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              typeOrganisation,
              style: MaquetteTokens.texte(
                taille: 13,
                couleur: MaquetteTokens.gris,
              ),
            ),
            const SizedBox(height: 16),
            _indicateurs(),
            if (indicateurs.isNotEmpty) const SizedBox(height: 8),
            for (final action in actions) _action(action),
          ],
        ),
      ),
    );
  }

  Widget _actionsTablette() {
    if (actions.isEmpty && indicateurs.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('actions-tablette-deux-colonnes'),
      color: MaquetteTokens.blanc,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: LayoutBuilder(
        builder: (context, contraintes) {
          final largeur = (contraintes.maxWidth - 10) / 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _indicateurs(deuxColonnes: true),
              if (indicateurs.isNotEmpty) const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 0,
                children: [
                  for (final action in actions)
                    SizedBox(
                      width: largeur,
                      child: _action(action, compacte: true),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _action(ActionRailWeb action, {bool compacte = false}) {
    final desactivee = action.onTap == null;
    final fond = action.principale && !desactivee
        ? MaquetteTokens.bleu
        : MaquetteTokens.surface;
    final couleur = action.principale && !desactivee
        ? MaquetteTokens.blanc
        : MaquetteTokens.encre;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        enabled: !desactivee,
        label: desactivee && action.raisonDesactivee != null
            ? '${action.libelle}. ${action.raisonDesactivee}'
            : action.libelle,
        child: Tooltip(
          message: desactivee
              ? (action.raisonDesactivee ?? 'Indisponible pour le moment.')
              : action.libelle,
          child: Material(
            color: fond,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('action-rail-${action.libelle}'),
              onTap: action.onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compacte ? 56 : 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      IconeLucide(
                        nom: action.icone,
                        taille: 23,
                        couleur: desactivee ? MaquetteTokens.gris : couleur,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              action.libelle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MaquetteTokens.texte(
                                taille: 14.5,
                                poids: FontWeight.w800,
                                couleur: desactivee
                                    ? MaquetteTokens.gris
                                    : couleur,
                              ),
                            ),
                            if (desactivee || action.detail != null)
                              Text(
                                desactivee
                                    ? (action.raisonDesactivee ??
                                          'Indisponible pour le moment.')
                                    : action.detail!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 12.5,
                                  couleur: action.principale && !desactivee
                                      ? MaquetteTokens.blanc
                                      : MaquetteTokens.gris,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (action.badge > 0)
                        MaquettePastille(valeur: action.badge),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
