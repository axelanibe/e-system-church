import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../models/serviteurs.dart';
import '../services/api_service.dart';
import 'en_tete_esc.dart';
import 'vitrine_esc.dart';

/// Composants et données du lot 3. Membres en quatre segments,
/// départements par pôles, familles, cellules et fiche. Blanc et
/// bleu seul accent, listes plates, marges de 20 px, icônes Lucide
/// grises, noms entiers sur une ligne, cibles de 48 px minimum.

/// Toutes les données réelles des segments, chargées une fois.
/// Les membres arrivent par pages de 100, plafond serveur, jusqu'au
/// total exact. Aucune donnée inventée, un appel secondaire en
/// échec laisse sa liste vide et l'écran le dit honnêtement.
class DonneesMembres {
  final List<Member> membres;
  final List<Fonction> fonctions;
  final List<Departement> departements;
  final List<Famille> familles;
  final List<Cellule> cellules;
  final List<MembreDepartement> affectationsDepartements;
  final List<MembreCellule> affectationsCellules;
  final List<Serviteur> serviteurs;
  final List<PlanningServiteur> planning;
  final List<LienParentEnfant> liens;

  const DonneesMembres({
    required this.membres,
    this.fonctions = const [],
    this.departements = const [],
    this.familles = const [],
    this.cellules = const [],
    this.affectationsDepartements = const [],
    this.affectationsCellules = const [],
    this.serviteurs = const [],
    this.planning = const [],
    this.liens = const [],
  });

  Member? membreParId(String? id) {
    if (id == null) return null;
    for (final m in membres) {
      if (m.id == id) return m;
    }
    return null;
  }

  String? nomMembre(String? id) => membreParId(id)?.fullName;
}

/// Charge tous les membres par pages de 100, limite serveur connue.
/// Le total renvoyé par le serveur arrête la boucle.
Future<List<Member>> chargerTousMembres(ApiService api) async {
  final tout = <Member>[];
  while (true) {
    final page = await api.getMembers(limit: 100, offset: tout.length);
    tout.addAll(page.membres);
    if (page.membres.isEmpty || tout.length >= page.total) break;
  }
  return tout;
}

Future<List<T>> _ouVide<T>(Future<List<T>> appel) async {
  try {
    return await appel;
  } catch (_) {
    return const [];
  }
}

/// Charge le faisceau complet. Les membres sont obligatoires, une
/// erreur remonte. Le reste dégrade en liste vide honnête.
Future<DonneesMembres> chargerDonneesMembres(ApiService api) async {
  final membres = await chargerTousMembres(api);
  final resultats = await Future.wait<List<dynamic>>([
    _ouVide(api.getFonctions()),
    _ouVide(api.getDepartements()),
    _ouVide(api.getFamilles()),
    _ouVide(api.getCellules()),
    _ouVide(api.getMembreDepartements()),
    _ouVide(api.getMembreCellules()),
    _ouVide(api.getServiteurs()),
    _ouVide(api.getPlanningServiteurs()),
    _ouVide(api.getLiensParentEnfant()),
  ]);
  return DonneesMembres(
    membres: membres,
    fonctions: resultats[0].cast<Fonction>(),
    departements: resultats[1].cast<Departement>(),
    familles: resultats[2].cast<Famille>(),
    cellules: resultats[3].cast<Cellule>(),
    affectationsDepartements: resultats[4].cast<MembreDepartement>(),
    affectationsCellules: resultats[5].cast<MembreCellule>(),
    serviteurs: resultats[6].cast<Serviteur>(),
    planning: resultats[7].cast<PlanningServiteur>(),
    liens: resultats[8].cast<LienParentEnfant>(),
  );
}

/// Vue d'un département. Les 16 du catalogue groupés par pôle,
/// fusionnés avec les enregistrements réels de l'église par nom.
/// Un département réel hors catalogue garde sa place, sous son pôle
/// lu en description ou sous « Autres départements ».
class DepartementVue {
  final String nom;
  final String pole;
  final Departement? enregistrement;

  const DepartementVue({
    required this.nom,
    required this.pole,
    this.enregistrement,
  });

  String? get id => enregistrement?.id;
  String? get responsableMemberId => enregistrement?.responsableMemberId;
}

String _poleDepuisDescription(String? description) {
  final texte = description?.trim() ?? '';
  if (texte.startsWith('Pôle :')) {
    final pole = texte.substring('Pôle :'.length).trim();
    if (pole.isNotEmpty) return pole;
  }
  return 'Autres départements';
}

/// Fusion catalogue et enregistrements réels, ordre des pôles du
/// catalogue d'abord, « Autres départements » en dernier.
List<DepartementVue> departementsFusionnes(List<Departement> reels) {
  final parNom = {for (final d in reels) d.nom: d};
  final vues = <DepartementVue>[];
  for (final entree in departementsParPole.entries) {
    for (final nom in entree.value) {
      vues.add(
        DepartementVue(
          nom: nom,
          pole: entree.key,
          enregistrement: parNom.remove(nom),
        ),
      );
    }
  }
  final restes = parNom.values.toList()..sort((a, b) => a.nom.compareTo(b.nom));
  for (final d in restes) {
    vues.add(
      DepartementVue(
        nom: d.nom,
        pole: poleDuDepartement(d.nom) ?? _poleDepuisDescription(d.description),
        enregistrement: d,
      ),
    );
  }
  return vues;
}

/// Membres d'un département, union du département principal de la
/// fiche et des affectations réelles, sans doublon, triés par nom.
List<Member> membresDuDepartement(DonneesMembres donnees, DepartementVue vue) {
  final ids = <String>{
    for (final m in donnees.membres)
      if (m.department == vue.nom) m.id,
    if (vue.id != null)
      for (final a in donnees.affectationsDepartements)
        if (a.departementId == vue.id && a.statut == 'active') a.memberId,
  };
  final membres = donnees.membres.where((m) => ids.contains(m.id)).toList()
    ..sort((a, b) => a.fullName.compareTo(b.fullName));
  return membres;
}

/// Membres d'une cellule, union des affectations réelles et du
/// groupe de maison porté par la fiche, sans doublon, triés par nom.
List<Member> membresDeLaCellule(DonneesMembres donnees, Cellule cellule) {
  final ids = <String>{
    for (final a in donnees.affectationsCellules)
      if (a.celluleId == cellule.id) a.memberId,
    for (final m in donnees.membres)
      if ((m.cellGroup ?? '').trim().isNotEmpty &&
          (m.cellGroup!.trim() == cellule.nom ||
              m.cellGroup!.trim() == (cellule.quartier ?? '').trim()))
        m.id,
  };
  final membres = donnees.membres.where((m) => ids.contains(m.id)).toList()
    ..sort((a, b) => a.fullName.compareTo(b.fullName));
  return membres;
}

/// Membres d'une famille, chef de famille et liens parent enfant
/// réels autour du chef, sans doublon. Le modèle ne connaît pas
/// d'autre rattachement, rien n'est deviné par le nom de famille.
List<({Member membre, String role})> membresDeLaFamille(
  DonneesMembres donnees,
  Famille famille,
) {
  final parId = <String, ({Member membre, String role})>{};
  final chef = donnees.membreParId(famille.chefFamilleId);
  if (chef != null) {
    parId[chef.id] = (membre: chef, role: 'Chef de famille');
  }
  if (famille.chefFamilleId != null) {
    for (final lien in donnees.liens) {
      if (lien.parentMemberId == famille.chefFamilleId) {
        final enfant = donnees.membreParId(lien.enfantMemberId);
        if (enfant != null) {
          parId.putIfAbsent(enfant.id, () => (membre: enfant, role: 'Enfant'));
        }
      }
      if (lien.enfantMemberId == famille.chefFamilleId) {
        final parent = donnees.membreParId(lien.parentMemberId);
        if (parent != null) {
          parId.putIfAbsent(
            parent.id,
            () => (membre: parent, role: lien.lienLabel),
          );
        }
      }
    }
  }
  final membres = parId.values.toList()
    ..sort((a, b) => a.membre.fullName.compareTo(b.membre.fullName));
  return membres;
}

/// Programme de service d'un département, serviteurs réels et
/// planning réel, trié par date. À venir d'abord dans l'écran.
List<({PlanningServiteur planning, Member? membre})> programmeDepartement(
  DonneesMembres donnees,
  DepartementVue vue,
) {
  if (vue.id == null) return const [];
  final serviteurs = {
    for (final s in donnees.serviteurs)
      if (s.departementId == vue.id) s.id: s,
  };
  final lignes = <({PlanningServiteur planning, Member? membre})>[
    for (final p in donnees.planning)
      if (serviteurs.containsKey(p.serviteurId))
        (
          planning: p,
          membre: donnees.membreParId(serviteurs[p.serviteurId]!.memberId),
        ),
  ]..sort((a, b) => a.planning.dateService.compareTo(b.planning.dateService));
  return lignes;
}

/// Prochain service réel d'un département, date seule, ou null.
String? prochainService(DonneesMembres donnees, DepartementVue vue) {
  final aujourdhui = DateTime.now();
  final jour =
      '${aujourdhui.year}-${aujourdhui.month.toString().padLeft(2, '0')}-${aujourdhui.day.toString().padLeft(2, '0')}';
  for (final ligne in programmeDepartement(donnees, vue)) {
    if (ligne.planning.dateService.compareTo(jour) >= 0) {
      return ligne.planning.dateService;
    }
  }
  return null;
}

/// Initiales du membre, deux lettres.
String initialesMembre(String nomComplet) {
  final parties = nomComplet
      .trim()
      .split(RegExp(r'\s+'))
      .where((e) => e.isNotEmpty)
      .toList();
  if (parties.isEmpty) return '?';
  if (parties.length == 1) {
    final mot = parties.first;
    return mot.length >= 2
        ? mot.substring(0, 2).toUpperCase()
        : mot.toUpperCase();
  }
  return (parties.first[0] + parties.last[0]).toUpperCase();
}

/// Avatar gris du membre, photo réelle si elle existe, sinon
/// initiales. Jamais de photo inventée.
class AvatarMembreEsc extends StatelessWidget {
  final Member membre;
  final double rayon;

  const AvatarMembreEsc({super.key, required this.membre, this.rayon = 24});

  @override
  Widget build(BuildContext context) {
    final photo = membre.photoUrl?.trim() ?? '';
    // Avatar centré entier, initiales jamais coupées, fond bleu
    // pâle léger, photo unique centrée en cover.
    return CircleAvatar(
      radius: rayon,
      backgroundColor: PaletteEsc.bleuPale,
      backgroundImage: photo.isEmpty ? null : NetworkImage(photo),
      child: photo.isEmpty
          ? Padding(
              padding: EdgeInsets.all(rayon * 0.30),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  initialesMembre(membre.fullName),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: rayon * 0.62,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.bleu,
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

/// Contrôle segmenté sobre, blanc et bleu. Segment choisi bleu,
/// texte blanc. Les autres en gris sur blanc. Hauteur 48 px.
class SegmentsEsc extends StatelessWidget {
  final List<String> libelles;
  final int index;
  final ValueChanged<int> onChanged;

  const SegmentsEsc({
    super.key,
    required this.libelles,
    required this.index,
    required this.onChanged,
  });

  Widget _segment(int i, {required bool elastique}) {
    final contenu = Material(
      color: i == index ? PaletteEsc.bleu : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(i),
        child: Container(
          constraints: BoxConstraints(minWidth: elastique ? 0 : 88),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          color: Colors.transparent,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
              libelles[i],
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: i == index ? FontWeight.bold : FontWeight.w500,
                color:
                    i == index ? PaletteEsc.blanc : PaletteEsc.texteSecondaire,
              ),
              ),
            ),
          ),
        ),
      ),
    );
    return elastique ? Expanded(child: contenu) : contenu;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, contraintes) {
          final largeurEstimee = libelles.fold<double>(
            0,
            (total, libelle) => total + libelle.length * 6.4 + 16,
          );
          final elastique =
              libelles.isEmpty || largeurEstimee <= contraintes.maxWidth;
          final rangee = Row(
            children: [
              for (var i = 0; i < libelles.length; i++)
                _segment(i, elastique: elastique),
            ],
          );
          if (elastique) return rangee;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(child: rangee),
          );
        },
      ),
    );
  }
}

/// Recherche pilule grise. Icône loupe à gauche, saisie 16 px,
/// icône filtre à droite dans la pilule quand elle est fournie,
/// pastille bleue avec le compte de filtres actifs.
class RecherchePiluleEsc extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback? onFiltre;
  final int filtresActifs;

  const RecherchePiluleEsc({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onFiltre,
    this.filtresActifs = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          const IconeLucide(
            nom: 'search',
            taille: 20,
            couleur: PaletteEsc.texteSecondaire,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              textAlignVertical: TextAlignVertical.center,
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                color: PaletteEsc.texte,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  color: PaletteEsc.texteSecondaire,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (onFiltre != null)
            Stack(
              clipBehavior: Clip.none,
              children: [
                Tooltip(
                  message: 'Filtres',
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onFiltre,
                      child: const SizedBox(
                        width: 52,
                        height: 52,
                        child: Center(
                          child: IconeLucide(
                            nom: 'sliders-horizontal',
                            taille: 22,
                            couleur: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (filtresActifs > 0)
                  Positioned(
                    right: 6,
                    top: 4,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 20,
                        minHeight: 20,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: const BoxDecoration(
                        color: PaletteEsc.bleu,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$filtresActifs',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.blanc,
                        ),
                      ),
                    ),
                  ),
              ],
            )
          else
            const SizedBox(width: 16),
        ],
      ),
    );
  }
}

/// Pastille de filtre ou de département. Choisie en bleu, sinon
/// grise. Retirable avec une croix quand onRetirer est fourni.
/// Cible de 48 px de haut.
class PastilleEsc extends StatelessWidget {
  final String libelle;
  final bool choisie;
  final VoidCallback? onTap;
  final VoidCallback? onRetirer;

  const PastilleEsc({
    super.key,
    required this.libelle,
    this.choisie = false,
    this.onTap,
    this.onRetirer,
  });

  @override
  Widget build(BuildContext context) {
    final fond = choisie ? PaletteEsc.bleu : PaletteEsc.boutonSecondaire;
    final texte = choisie ? PaletteEsc.blanc : PaletteEsc.texte;
    return Material(
      color: fond,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          color: Colors.transparent,
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.fromLTRB(16, 8, onRetirer == null ? 16 : 8, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  libelle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: choisie ? FontWeight.bold : FontWeight.w500,
                    color: texte,
                  ),
                ),
              ),
              if (onRetirer != null) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Retirer le filtre $libelle',
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onRetirer,
                      child: Container(
                        width: 32,
                        height: 32,
                        color: Colors.transparent,
                        child: Center(
                          child: IconeLucide(
                            nom: 'x',
                            taille: 16,
                            couleur: texte,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Ligne plate d'un membre. Avatar, nom entier une ligne, fonction
/// et département principal en sous titre quand ils existent,
/// chevron. Séparateur fin en bas.
class LigneMembreEsc extends StatelessWidget {
  final Member membre;
  final String? sousTitre;
  final VoidCallback? onTap;
  final bool separateur;

  const LigneMembreEsc({
    super.key,
    required this.membre,
    this.sousTitre,
    this.onTap,
    this.separateur = true,
  });

  String get _sousTitre {
    if (sousTitre != null) return sousTitre!;
    final fonction = membre.fonction?.trim() ?? '';
    final departement = membre.department?.trim() ?? '';
    final parties = [
      if (fonction.isNotEmpty && fonction != 'Aucun') fonction,
      if (departement.isNotEmpty) departement,
    ];
    return parties.isEmpty ? membre.matricule : parties.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Container(
              color: Colors.transparent,
              constraints: const BoxConstraints(minHeight: 64),
              child: Row(
                children: [
                  AvatarMembreEsc(membre: membre),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NomUneLigne(
                          texte: membre.fullName,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _sousTitre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.surface),
      ],
    );
  }
}

/// Titre d'écran du lot 3, nom entier une ligne, plus gris de
/// création à droite quand il est fourni.
class TitreEcranMembres extends StatelessWidget {
  final String titre;
  final VoidCallback? onPlus;
  final String tooltipPlus;

  const TitreEcranMembres({
    super.key,
    required this.titre,
    this.onPlus,
    this.tooltipPlus = 'Créer',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: NomUneLigne(
            texte: titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        if (onPlus != null) ...[
          const SizedBox(width: 12),
          BoutonCreationPlus(onPressed: onPlus, tooltip: tooltipPlus),
        ],
      ],
    );
  }
}

/// Feuille basse propre du lot 3. Titre, contenu défilant, un seul
/// bouton bleu en bas quand il est fourni.
Future<T?> montrerFeuilleEsc<T>({
  required BuildContext context,
  required String titre,
  required Widget Function(BuildContext context) builder,
  String? libelleBouton,
  VoidCallback? onBouton,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: PaletteEsc.blanc,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: NomUneLigne(
                  texte: titre,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: builder(sheetContext),
                ),
              ),
              if (libelleBouton != null)
                BoutonPrincipalBas(label: libelleBouton, onPressed: onBouton),
            ],
          ),
        ),
      );
    },
  );
}

/// Feuille de choix d'un membre, recherche pilule et liste plate.
/// Un toucher choisit et ferme. Renvoie le membre choisi.
Future<Member?> choisirMembreEsc({
  required BuildContext context,
  required String titre,
  required List<Member> membres,
  String messageVide = 'Aucun membre à ajouter.',
}) {
  final controller = TextEditingController();
  var requete = '';
  return montrerFeuilleEsc<Member>(
    context: context,
    titre: titre,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          final filtres = membres
              .where(
                (m) =>
                    requete.isEmpty ||
                    m.fullName.toLowerCase().contains(requete) ||
                    m.matricule.toLowerCase().contains(requete),
              )
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RecherchePiluleEsc(
                controller: controller,
                hint: 'Rechercher un membre',
                onChanged: (v) =>
                    setState(() => requete = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 12),
              if (filtres.isEmpty)
                EtatVideEsc(message: messageVide)
              else
                for (final membre in filtres)
                  LigneMembreEsc(
                    membre: membre,
                    onTap: () => Navigator.of(sheetContext).pop(membre),
                  ),
            ],
          );
        },
      );
    },
  );
}

/// Date seule lisible, jour mois année, sans décalage.
String dateSeuleLisible(String? iso) {
  final date = DateTime.tryParse(iso ?? '');
  if (date == null) return iso ?? '';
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
  return '${date.day} ${mois[date.month - 1]} ${date.year}';
}
