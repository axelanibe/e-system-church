import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/member.dart';
import '../models/messagerie.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import 'mes_sanctions_screen.dart';
import 'messagerie_conversation_screen.dart';
import 'messagerie_moderation_screen.dart';

/// Liste des conversations (T-Msg-1, spécification §6), façon
/// Messenger : avatars à initiales, aperçu du dernier message,
/// heure, pastille de non lus, recherche, filtres Toutes, Non lues,
/// Directes, Groupes, Pastorale, pagination 4 par 4 (maquette ESC,
/// vue Messagerie). Le serveur ne renvoie ni aperçu ni non lus :
/// ils sont calculés ici, à partir des messages lus pour chaque
/// conversation (voir `models/messagerie.dart`).
class MessagerieListeScreen extends StatefulWidget {
  /// [sansAppBar] : poussé sans sa propre barre (l'en-tête de
  /// l'écran parent donne déjà le titre). Modération et sanctions
  /// vivent alors hors de portée : l'usage actuel pousse toujours
  /// l'écran avec sa barre.
  final bool sansAppBar;

  const MessagerieListeScreen({super.key, this.sansAppBar = false});

  @override
  State<MessagerieListeScreen> createState() => _MessagerieListeScreenState();
}

class _MessagerieListeScreenState extends State<MessagerieListeScreen> {
  String _filtre = 'toutes';

  /// Conversations affichées : 4 d'abord, « Afficher plus » ensuite
  /// (maquette ESC, pagination de la vue Messagerie).
  int _limiteAffichee = 4;

  /// Recherche locale dans les conversations (T2) : nom affiché et
  /// aperçu du dernier message, insensible aux accents.
  final _rechercheController = TextEditingController();
  String _recherche = '';
  List<ConversationMessagerie> _conversations = [];
  Map<String, Member> _membresParId = {};
  String? _monMembreId;
  bool _chargement = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final api = context.read<AppState>().api;
    final monEmail = context.read<AppState>().user?.email;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      await MessagerieLectureService.instance.charger();
      final conversations = await api.getConversationsMessagerie();
      // Noms des membres et mon identifiant (pour les non lus et les
      // titres des directes) : une seule lecture de la liste, qui ne
      // contient que les membres de mon église.
      var membresParId = <String, Member>{};
      String? monMembreId;
      try {
        final page = await api.getMembers(limit: 100);
        membresParId = {for (final membre in page.membres) membre.id: membre};
        monMembreId = trouverMonMembreId(page.membres, monEmail);
      } catch (_) {
        // Sans la liste des membres, les noms s'affichent par défaut
        // et les non lus comptent tous les messages récents.
      }
      // Aperçu et non lus, conversation par conversation : un échec
      // sur l'une n'empêche pas les autres de s'afficher.
      final lecture = MessagerieLectureService.instance;
      final enrichies = <ConversationMessagerie>[];
      for (final conversation in conversations) {
        try {
          final messages = await api.getMessagesConversation(conversation.id);
          enrichies.add(
            conversation.copyWith(
              dernierMessage: messages.isEmpty ? null : messages.last.content,
              nonLus: compterMessagesNonLus(
                messages,
                monMembreId,
                lecture.luLe(conversation.id),
              ),
            ),
          );
        } catch (_) {
          enrichies.add(conversation);
        }
      }
      if (!mounted) return;
      setState(() {
        _conversations = enrichies;
        _membresParId = membresParId;
        _monMembreId = monMembreId;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = e.toString();
      });
    }
  }

  List<ConversationMessagerie> get _filtrees {
    final List<ConversationMessagerie> parType;
    switch (_filtre) {
      case 'nonLues':
        parType = _conversations.where((c) => c.nonLus > 0).toList();
      case 'directe':
        parType = _conversations.where((c) => c.type == 'directe').toList();
      case 'groupes':
        parType = _conversations.where((c) => c.estGroupe).toList();
      case 'pastorale':
        parType = _conversations.where((c) => c.type == 'pastorale').toList();
      default:
        parType = _conversations;
    }
    final mots =
        normaliserRecherche(
          _recherche,
        ).split(RegExp(r'\s+')).where((mot) => mot.isNotEmpty).toList();
    if (mots.isEmpty) return parType;
    return parType.where((conversation) {
      final texte = normaliserRecherche(
        '${_nomAffiche(conversation)} ${conversation.dernierMessage ?? ''}',
      );
      return mots.every(texte.contains);
    }).toList();
  }

  /// Conversations affichées : 4 d'abord, « Afficher plus » ensuite.
  List<ConversationMessagerie> get _affichees =>
      _filtrees.take(_limiteAffichee).toList();

  /// Compteur maquette : « N conversation(s) ».
  String get _libelleCompteur {
    final total = _conversations.length;
    return '$total conversation${total == 1 ? '' : 's'}';
  }

  /// Nom affiché : titre quand il existe, sinon, pour une directe,
  /// le nom de l'autre membre (dernier expéditeur), sinon un libellé
  /// neutre. Le serveur ne renvoie pas les participants en T-Msg-0.
  String _nomAffiche(ConversationMessagerie conversation) {
    if (conversation.title != null && conversation.title!.trim().isNotEmpty) {
      return conversation.title!.trim();
    }
    if (conversation.type == 'directe') return 'Conversation directe';
    if (conversation.type == 'pastorale') return 'Conversation pastorale';
    return 'Groupe';
  }

  String _initiales(String nom) {
    final mots = nom.split(' ').where((m) => m.isNotEmpty).toList();
    if (mots.isEmpty) return '?';
    if (mots.length == 1) return mots.first[0].toUpperCase();
    return (mots.first[0] + mots.last[0]).toUpperCase();
  }

  Future<void> _ouvrir(ConversationMessagerie conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => MessagerieConversationScreen(
              conversation: conversation,
              titre: _nomAffiche(conversation),
              monMembreId: _monMembreId,
              nomsMembres: {
                for (final e in _membresParId.entries) e.key: e.value.fullName,
              },
            ),
      ),
    );
    // Retour : la lecture vient d'être marquée, on rafraîchit.
    if (mounted) _charger();
  }

  /// Ligne maquette : avatar 36, titre 13.5, aperçu 12, heure 12,
  /// pastille or du nombre de non lus (modèle CP), chevron à droite.
  Widget _ligneConversation(ConversationMessagerie conversation, String nom) {
    return InkWell(
      onTap: () => _ouvrir(conversation),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: PaletteAdmin.violet,
              ),
              alignment: Alignment.center,
              child: Text(
                _initiales(nom),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          conversation.nonLus > 0
                              ? FontWeight.bold
                              : FontWeight.w600,
                      color: PaletteAdmin.texte,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (conversation.estTemporaire)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PaletteAdmin.orClair,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          conversation.libelleTemporaire,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: PaletteAdmin.ambre,
                          ),
                        ),
                      ),
                    ),
                  Text(
                    conversation.dernierMessage ??
                        'Aucun message pour l’instant.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          conversation.nonLus > 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                      color:
                          conversation.nonLus > 0
                              ? PaletteAdmin.violet
                              : PaletteAdmin.texteAttenue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  heureCourteConversation(conversation.lastMessageAt),
                  style: const TextStyle(
                    fontSize: 12,
                    color: PaletteAdmin.texteAttenue,
                  ),
                ),
                if (conversation.nonLus > 0) ...[
                  const SizedBox(height: 4),
                  Container(
                    constraints: const BoxConstraints(
                      minWidth: 20,
                      minHeight: 20,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: PaletteAdmin.or,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${conversation.nonLus}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: PaletteAdmin.violetFonce,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 4),
            const IconeLucide(
              nom: 'chevron-right',
              couleur: PaletteAdmin.texteAttenue,
              taille: 20,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          widget.sansAppBar
              ? null
              : AppBar(
                title: const Text('Messagerie'),
                // Liseré or 3 px sous la barre : signature visuelle de
                // la messagerie, aussi dans chaque conversation.
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: Container(height: 3, color: PaletteAdmin.or),
                ),
                // Modération et sanctions en en-tête (T-Msg-4) : la
                // carte blanche de la maquette ne porte que les
                // filtres et la liste.
                actions: [
                  if (context.read<AppState>().isAdmin)
                    IconButton(
                      icon: const Icon(Icons.shield_outlined),
                      tooltip: 'Modération',
                      onPressed:
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder:
                                  (_) => const MessagerieModerationScreen(),
                            ),
                          ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.gavel_outlined),
                    tooltip: 'Mes sanctions',
                    onPressed:
                        () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MesSanctionsScreen(),
                          ),
                        ),
                  ),
                ],
              ),
      body:
          _chargement
              ? const AppLoading()
              : _erreur != null
              ? AppError(message: _erreur!, onRetry: _charger)
              : RefreshIndicator(
                onRefresh: _charger,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(
                    children: [
                      // En-tête : titre et compteur sur une seule
                      // ligne, bouton or « + Nouveau » à droite. La
                      // colonne empilait le titre au-dessus du
                      // compteur : l'en-tête faisait deux lignes et
                      // repoussait la carte vers le bas (restes
                      // web21). Une ligne, ellipses si le texte est
                      // agrandi, le bouton garde sa largeur finie et
                      // ne pousse plus le titre.
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Flexible(
                                  child: Text(
                                    'Messagerie',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: PaletteAdmin.texte,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _libelleCompteur,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    softWrap: false,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PaletteAdmin.texteAttenue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: _nouvelleConversation,
                            icon: const IconeLucide(nom: 'plus'),
                            label: const Text('+ Nouveau'),
                            style: FilledButton.styleFrom(
                              // Largeur finie (thème membre et thème
                              // global : minimum infini) : un minimum
                              // infini casse tout bouton dans une
                              // ligne, le titre et le compteur se
                              // retrouvent écrasés en colonne
                              // verticale (correction écarts web20).
                              minimumSize: const Size(64, 48),
                              // Maquette Charismatic : bouton principal
                              // violet fond, texte blanc (et non or).
                              backgroundColor: PaletteAdmin.violet,
                              foregroundColor: Colors.white,
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: PaletteAdmin.bordure),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              TextField(
                                controller: _rechercheController,
                                decoration: const InputDecoration(
                                  hintText: 'Rechercher une conversation…',
                                  // Conteneur fixe 48 px (correction
                                  // web27) : le préfixe impose 48 px
                                  // minimum à son enfant, ce qui
                                  // gonflait la loupe à 48 px.
                                  prefixIcon: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Center(
                                      child: IconeLucide(
                                          nom: 'search', taille: 16),
                                    ),
                                  ),
                                ),
                                textInputAction: TextInputAction.search,
                                onChanged:
                                    (valeur) => setState(() {
                                      _recherche = valeur;
                                      _limiteAffichee = 4;
                                    }),
                              ),
                              const SizedBox(height: 12),
                              // Défilement horizontal : les filtres ne
                              // tiennent pas sur un téléphone étroit
                              // quand la taille du texte est agrandie
                              // (Très grand).
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final (valeur, libelle) in const [
                                      ('toutes', 'Toutes'),
                                      ('nonLues', 'Non lues'),
                                      ('directe', 'Directes'),
                                      ('groupes', 'Groupes'),
                                      ('pastorale', 'Pastorale'),
                                    ])
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 8,
                                        ),
                                        child: ChoiceChip(
                                          label: Text(libelle),
                                          selected: _filtre == valeur,
                                          selectedColor: PaletteAdmin.violet,
                                          backgroundColor: Colors.white,
                                          side: const BorderSide(
                                            color: PaletteAdmin.bordure,
                                          ),
                                          labelStyle: TextStyle(
                                            color:
                                                _filtre == valeur
                                                    ? Colors.white
                                                    : PaletteAdmin.violet,
                                          ),
                                          onSelected:
                                              (_) => setState(() {
                                                _filtre = valeur;
                                                _limiteAffichee = 4;
                                              }),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Expanded(
                                child:
                                    _filtrees.isEmpty
                                        ? EmptyState(
                                          icon: Icons.chat_bubble_outline,
                                          message:
                                              _recherche.trim().isNotEmpty
                                                  ? 'Aucune conversation trouvée pour '
                                                      '« ${_recherche.trim()} ».'
                                                  : _filtre == 'toutes'
                                                  ? 'Aucune conversation pour l’instant.\nÉcrivez à un membre de votre église pour commencer.'
                                                  : 'Aucune conversation dans ce filtre.',
                                          actionLabel: 'Nouvelle conversation',
                                          onAction: _nouvelleConversation,
                                        )
                                        : ListView.separated(
                                          itemCount: _affichees.length,
                                          separatorBuilder:
                                              (_, _) => const Divider(
                                                height: 1,
                                                color: PaletteAdmin.bordure,
                                              ),
                                          itemBuilder: (context, index) {
                                            final conversation =
                                                _affichees[index];
                                            final nom = _nomAffiche(
                                              conversation,
                                            );
                                            return _ligneConversation(
                                              conversation,
                                              nom,
                                            );
                                          },
                                        ),
                              ),
                              if (_filtrees.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                const Divider(
                                  height: 1,
                                  color: PaletteAdmin.bordure,
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Affichage ${_affichees.length} sur ${_filtrees.length}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PaletteAdmin.texteAttenue,
                                      ),
                                    ),
                                    if (_affichees.length < _filtrees.length)
                                      FilledButton(
                                        onPressed:
                                            () => setState(
                                              () => _limiteAffichee += 4,
                                            ),
                                        style: FilledButton.styleFrom(
                                          // Largeur finie, comme
                                          // « + Nouveau » : un minimum
                                          // infini casse tout bouton
                                          // dans une ligne (correction
                                          // écarts web20).
                                          minimumSize: const Size(64, 48),
                                          backgroundColor:
                                              PaletteAdmin.surfaceDouce,
                                          foregroundColor: PaletteAdmin.violet,
                                          textStyle: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                        ),
                                        child: const Text('Afficher plus'),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
    );
  }

  /// Création : type, puis membres de la même église. La liste des
  /// membres vient de l'API, déjà limitée à l'église active : aucun
  /// groupe ne peut mélanger deux églises.
  Future<void> _nouvelleConversation() async {
    final api = context.read<AppState>().api;
    List<Member> membres;
    try {
      membres = (await api.getMembers(limit: 100)).membres;
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    if (!mounted) return;
    final creee = await showModalBottomSheet<ConversationMessagerie>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _FeuilleNouvelleConversation(membres: membres),
    );
    if (creee != null && mounted) {
      await _ouvrir(creee);
    }
  }
}

/// Feuille de création d'une conversation : type, titre pour les
/// groupes, sélection de membres de la même église.
class _FeuilleNouvelleConversation extends StatefulWidget {
  final List<Member> membres;

  const _FeuilleNouvelleConversation({required this.membres});

  @override
  State<_FeuilleNouvelleConversation> createState() =>
      _FeuilleNouvelleConversationState();
}

class _FeuilleNouvelleConversationState
    extends State<_FeuilleNouvelleConversation> {
  String _type = 'directe';
  final _titreController = TextEditingController();
  final _selection = <String>{};
  bool _tousLesMembres = false;
  bool _enCours = false;

  /// Durée du groupe : permanente par défaut, temporaire avec une
  /// durée en mois sinon. Sans effet pour une directe.
  String _dureeType = 'permanent';
  int _dureeMois = 3;

  @override
  void dispose() {
    _titreController.dispose();
    super.dispose();
  }

  List<Member> get _selectionnes {
    if (_type == 'groupe_eglise' && _tousLesMembres) {
      return widget.membres;
    }
    return widget.membres.where((m) => _selection.contains(m.id)).toList();
  }

  bool get _valide {
    if (_type == 'directe') return _selection.length == 1;
    return _selectionnes.isNotEmpty && _titreController.text.trim().isNotEmpty;
  }

  Future<void> _creer() async {
    if (!_valide || _enCours) return;
    final estGroupe = _type != 'directe';
    setState(() => _enCours = true);
    try {
      final conversation = await context
          .read<AppState>()
          .api
          .creerConversationMessagerie(
            type: _type,
            title: _type == 'directe' ? null : _titreController.text.trim(),
            participantMemberIds: _selectionnes.map((m) => m.id).toList(),
            dureeType: estGroupe ? _dureeType : 'permanent',
            dureeMois:
                estGroupe && _dureeType == 'temporaire' ? _dureeMois : null,
          );
      if (mounted) Navigator.of(context).pop(conversation);
    } catch (e) {
      if (mounted) {
        setState(() => _enCours = false);
        showApiError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final estGroupe = _type != 'directe';
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LigneRetour(onPressed: () => Navigator.of(context).pop()),
          const SizedBox(height: 12),
          const Text(
            'Nouvelle conversation',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final (valeur, libelle) in const [
                ('directe', 'Directe'),
                ('groupe_departement', 'Groupe de département'),
                ('groupe_eglise', 'Groupe d’église'),
              ])
                ChoiceChip(
                  label: Text(libelle),
                  selected: _type == valeur,
                  onSelected:
                      (_) => setState(() {
                        _type = valeur;
                        _selection.clear();
                        _tousLesMembres = false;
                      }),
                ),
            ],
          ),
          if (estGroupe) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _titreController,
              // 16 px minimum : Safari iPhone ne zoome pas. Le plancher
              // est dans AppTheme (bodyLarge compensé).
              decoration: const InputDecoration(
                labelText: 'Nom du groupe',
                hintText: 'Par exemple : Chorale',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (estGroupe) ...[
            const SizedBox(height: 12),
            const Text(
              'Durée du groupe',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (valeur, libelle) in const [
                  ('permanent', 'Permanent'),
                  ('temporaire', 'Temporaire'),
                ])
                  ChoiceChip(
                    label: Text(libelle),
                    selected: _dureeType == valeur,
                    onSelected: (_) => setState(() => _dureeType = valeur),
                  ),
              ],
            ),
            if (_dureeType == 'temporaire') ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: _dureeMois,
                decoration: const InputDecoration(labelText: 'Durée en mois'),
                items: [
                  for (final mois in dureesGroupeMois)
                    DropdownMenuItem(
                      value: mois,
                      child: Text(mois == 1 ? '1 mois' : '$mois mois'),
                    ),
                ],
                onChanged: (valeur) => setState(() => _dureeMois = valeur ?? 3),
              ),
              const SizedBox(height: 4),
              const Text(
                'Le groupe disparaît à la fin de cette durée.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ],
          if (_type == 'groupe_eglise') ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tous les membres de l’église'),
              value: _tousLesMembres,
              onChanged:
                  (valeur) => setState(() => _tousLesMembres = valeur ?? false),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _type == 'directe'
                ? 'Choisissez un membre de votre église.'
                : 'Choisissez les membres du groupe.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 280,
            child:
                _tousLesMembres && _type == 'groupe_eglise'
                    ? Center(
                      child: Text(
                        '${widget.membres.length} membres seront ajoutés.',
                        style: const TextStyle(fontSize: 14),
                      ),
                    )
                    : widget.membres.isEmpty
                    ? const Center(
                      child: Text(
                        'Aucun membre dans votre église.',
                        style: TextStyle(fontSize: 14),
                      ),
                    )
                    : ListView.builder(
                      itemCount: widget.membres.length,
                      itemBuilder: (context, index) {
                        final membre = widget.membres[index];
                        final choisi = _selection.contains(membre.id);
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(membre.fullName),
                          subtitle: Text(membre.matricule),
                          value: choisi,
                          onChanged:
                              (valeur) => setState(() {
                                if (_type == 'directe') {
                                  _selection.clear();
                                  if (valeur ?? false) {
                                    _selection.add(membre.id);
                                  }
                                } else if (valeur ?? false) {
                                  _selection.add(membre.id);
                                } else {
                                  _selection.remove(membre.id);
                                }
                              }),
                        );
                      },
                    ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _valide && !_enCours ? _creer : null,
              child:
                  _enCours
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Text('Créer la conversation'),
            ),
          ),
        ],
      ),
    );
  }
}
