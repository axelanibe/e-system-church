import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/member.dart';
import '../models/messagerie.dart';
import '../services/membres_pagination.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/messagerie_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'messages_fidele_screen.dart';
import 'mes_sanctions_screen.dart';
import 'messagerie_conversation_screen.dart';
import 'messagerie_moderation_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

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

  /// Onglet Clavardage du fidèle, lot 6 : le fil privé avec mon
  /// église reste en première ligne, avant les conversations.
  final bool avecFilEglise;

  const MessagerieListeScreen({
    super.key,
    this.sansAppBar = false,
    this.avecFilEglise = false,
  });

  @override
  State<MessagerieListeScreen> createState() => _MessagerieListeScreenState();
}

class _MessagerieListeScreenState extends State<MessagerieListeScreen> {
  String _filtre = 'toutes';

  /// Conversations affichées : 4 d'abord, « Afficher plus » ensuite
  /// (maquette ESC, pagination de la vue Messagerie).
  int _limiteAffichee = 100000;

  /// Recherche locale dans les conversations (T2) : nom affiché et
  /// aperçu du dernier message, insensible aux accents.
  final _rechercheController = TextEditingController();
  String _recherche = '';
  List<ConversationMessagerie> _conversations = [];
  Map<String, Member> _membresParId = {};
  Map<String, String> _nomParConversation = {};
  String? _monMembreId;
  bool _chargement = true;
  String? _erreur;
  String? _avertissement;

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
      String? avertissementMembres;
      try {
        // Tous les membres, page par page : aucun plafond à 100.
        final tous = await chargerTousLesMembres(api);
        membresParId = {for (final membre in tous) membre.id: membre};
        monMembreId = trouverMonMembreId(tous, monEmail);
      } catch (e) {
        // Les conversations restent affichées, mais l'échec n'est
        // plus avalé : message simple en tête de liste.
        avertissementMembres =
            'Membres indisponibles. ${messageErreurSimple(e)}';
      }
      // Aperçu et non lus, conversation par conversation : un échec
      // sur l'une n'empêche pas les autres de s'afficher.
      final lecture = MessagerieLectureService.instance;
      final enrichies = <ConversationMessagerie>[];
      final noms = <String, String>{};
      for (final conversation in conversations) {
        try {
          final messages = await api.getMessagesConversation(conversation.id);
          for (final message in messages.reversed) {
            if (message.senderId != monMembreId) {
              final nom = membresParId[message.senderId]?.fullName;
              if (nom != null && nom.trim().isNotEmpty) {
                noms[conversation.id] = nom.trim();
              }
              break;
            }
          }
          enrichies.add(
            conversation.copyWith(
              dernierMessage: messages.isEmpty ? null : messages.last.content,
              nonLus:
                  messages.isEmpty
                  ? conversation.nonLus
                  : compterMessagesNonLus(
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
        _nomParConversation = noms;
        _monMembreId = monMembreId;
        _avertissement = avertissementMembres;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = messageErreurSimple(e);
      });
    }
  }

  List<ConversationMessagerie> get _filtrees {
    final List<ConversationMessagerie> parType;
    final actives = _conversations.where((c) => !c.archivee).toList();
    switch (_filtre) {
      case 'nonLues':
        parType = actives.where((c) => c.nonLus > 0).toList();
      case 'epinglees':
        parType = actives.where((c) => c.epinglee).toList();
      case 'archivees':
        parType = _conversations.where((c) => c.archivee).toList();
      case 'directe':
        parType = actives.where((c) => c.type == 'directe').toList();
      case 'groupes':
        parType = actives.where((c) => c.estGroupe).toList();
      case 'pastorale':
        parType = actives.where((c) => c.type == 'pastorale').toList();
      default:
        parType = actives;
    }
    final mots =
        normaliserRecherche(
          _recherche,
        ).split(RegExp(r'\s+')).where((mot) => mot.isNotEmpty).toList();
    final cherchees =
        mots.isEmpty
        ? parType
        : parType.where((conversation) {
            final texte = normaliserRecherche(
              '${_nomAffiche(conversation)} ${conversation.dernierMessage ?? ''}',
            );
            return mots.every(texte.contains);
          }).toList();
    return trierConversationsSmart(cherchees);
  }

  /// Conversations affichées : 4 d'abord, « Afficher plus » ensuite.
  List<ConversationMessagerie> get _affichees =>
      _filtrees.take(_limiteAffichee).toList();

  /// Nom affiché : titre quand il existe, sinon, pour une directe,
  /// le nom de l'autre membre (dernier expéditeur), sinon un libellé
  /// neutre. Le serveur ne renvoie pas les participants en T-Msg-0.
  String _nomAffiche(ConversationMessagerie conversation) {
    if (conversation.title != null && conversation.title!.trim().isNotEmpty) {
      return conversation.title!.trim();
    }
    final participant = conversation.autreParticipant?.fullName.trim() ?? '';
    if (participant.isNotEmpty) return participant;
    final expediteur = _nomParConversation[conversation.id]?.trim() ?? '';
    if (expediteur.isNotEmpty) return expediteur;
    if (conversation.type == 'pastorale') return 'Pastorale';
    if (conversation.estGroupe) return 'Groupe sans nom';
    return 'Membre';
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

  /// Préférence par participant (migration 073) : épingler, archiver,
  /// silence des notifications. Le serveur fait foi, la liste se met
  /// à jour avec sa réponse.
  Future<void> _preference(
    ConversationMessagerie conversation,
    String action,
  ) async {
    try {
      final maj = await context.read<AppState>().api.setPreferencesConversation(
        conversation.id,
        epingler: action == 'epingler' ? !conversation.epinglee : null,
        archiver: action == 'archiver' ? !conversation.archivee : null,
        silence: action == 'silence' ? !conversation.notificationsMuted : null,
      );
      if (!mounted) return;
      setState(() {
        _conversations = [
              for (final c in _conversations)
                if (c.id == conversation.id)
                  c.copyWith(
                    pinnedAt: maj.pinnedAt,
                    effacerPinned: maj.pinnedAt == null,
                    archivedAt: maj.archivedAt,
                    effacerArchived: maj.archivedAt == null,
                    notificationsMuted: maj.notificationsMuted,
                  )
                else
                  c,
            ]..sort((a, b) {
              if (a.archivee != b.archivee) return a.archivee ? 1 : -1;
              if (a.epinglee != b.epinglee) return a.epinglee ? -1 : 1;
              final da = a.lastMessageAt ?? a.createdAt;
              final db = b.lastMessageAt ?? b.createdAt;
              if (da == null || db == null) return 0;
              return db.compareTo(da);
            });
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Carte conversation, disposition de référence, marge basse 8,
  /// rayon 12, bordure grise, avatar rayon 20, nom et date 12 sur
  /// la première ligne, aperçu dessous, pastille bleue des non lus.
  Widget _ligneConversation(ConversationMessagerie conversation, String nom) {
    final date = heureCourteConversation(conversation.lastMessageAt);
    return VerreMessagerie(
      marge: const EdgeInsets.only(bottom: 8),
      onTap: () => _ouvrir(conversation),
      enfant: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: AvatarMessagerie(nom: nom, radius: 20),
        title: Row(
          children: [
            Expanded(
              child: NomUneLigne(
                texte: nom,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight:
                      conversation.nonLus > 0
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
            if (date.isNotEmpty)
              Text(
                date,
                style: const TextStyle(
                  fontSize: 12,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (conversation.estTemporaire)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    conversation.libelleTemporaire,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
              ),
            Text(
              conversation.dernierMessage ?? 'Aucun message pour l’instant.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight:
                    conversation.nonLus > 0 ? FontWeight.w700 : FontWeight.w400,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (conversation.epinglee)
              const Icon(Icons.push_pin, size: 16, color: PaletteEsc.bleu),
            if (conversation.notificationsMuted)
              const Icon(
                Icons.notifications_off,
                size: 16,
                color: PaletteEsc.texteSecondaire,
              ),
            if (conversation.nonLus > 0)
              Container(
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: PaletteEsc.bleu,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${conversation.nonLus}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: PaletteEsc.blanc,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            PopupMenuButton<String>(
              tooltip: 'Actions',
              onSelected: (action) => _preference(conversation, action),
              itemBuilder:
                  (context) => [
                PopupMenuItem(
                  value: 'epingler',
                  child: Text(
                    conversation.epinglee ? 'Désépingler' : 'Épingler',
                  ),
                ),
                PopupMenuItem(
                  value: 'archiver',
                  child: Text(
                    conversation.archivee ? 'Désarchiver' : 'Archiver',
                  ),
                ),
                PopupMenuItem(
                  value: 'silence',
                  child: Text(
                    conversation.notificationsMuted
                        ? 'Activer les notifications'
                        : 'Silence',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Puce de filtre, touche 44, sélection bleue texte blanc,
  /// icône 16 quand le filtre en porte une.
  int _compteFiltre(String valeur) => switch (valeur) {
    'nonLues' =>
      _conversations.where((c) => !c.archivee && c.nonLus > 0).length,
    'epinglees' =>
      _conversations.where((c) => !c.archivee && c.epinglee).length,
    'archivees' => _conversations.where((c) => c.archivee).length,
    'directe' =>
      _conversations.where((c) => !c.archivee && c.type == 'directe').length,
    'groupes' => _conversations.where((c) => !c.archivee && c.estGroupe).length,
    'pastorale' =>
      _conversations.where((c) => !c.archivee && c.type == 'pastorale').length,
    _ => _conversations.where((c) => !c.archivee).length,
  };

  Widget _puceFiltre(String valeur, String libelle, String? icone) {
    final choisi = _filtre == valeur;
    return Material(
      color:
          choisi ? PaletteEsc.bleu : PaletteEsc.blanc.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: choisi ? PaletteEsc.bleu : PaletteEsc.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap:
            () => setState(() {
          _filtre = valeur;
          _limiteAffichee = 100000;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                IconeLucide(
                  nom: icone,
                  taille: 16,
                  couleur: choisi ? PaletteEsc.blanc : PaletteEsc.texte,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                libelle,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: choisi ? PaletteEsc.blanc : PaletteEsc.texte,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${_compteFiltre(valeur)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: choisi ? PaletteEsc.blanc : PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titre = widget.avecFilEglise ? 'Clavardage' : 'Messagerie';
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            BandeMessagerie(
              titre: titre,
              onRetour:
                  widget.sansAppBar
                  ? null
                  : () => Navigator.of(context).maybePop(),
              actions: [
                if (!widget.sansAppBar)
                  BoutonMessagerie44(
                    icone: 'more-horizontal',
                    tooltip: 'Plus d’actions',
                    onPressed: _menuListe,
                  ),
                BoutonMessagerie44(
                  icone: 'plus',
                  tooltip: 'Nouveau message',
                  onPressed: _nouvelleConversation,
                ),
              ],
            ),
            Expanded(
              child:
                  _chargement
                  ? const AppLoading()
                  : _erreur != null
                  ? AppError(message: _erreur!, onRetry: _charger)
                  : RefreshIndicator(
                      onRefresh: _charger,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                          12,
                          12,
                          12,
                          16 + MediaQuery.paddingOf(context).bottom,
                        ),
                        children: [
                          ChampRechercheEsc(
                            controller: _rechercheController,
                            aide: 'Rechercher',
                              onChanged:
                                  (valeur) => setState(() {
                              _recherche = valeur;
                              _limiteAffichee = 100000;
                            }),
                          ),
                          if (_avertissement != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _avertissement!,
                              style: const TextStyle(
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          if (widget.avecFilEglise)
                            VerreMessagerie(
                              marge: EdgeInsets.zero,
                              enfant: ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                minTileHeight: 56,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 2,
                                ),
                                  leading: AvatarMessagerie(
                                    nom:
                                        context
                                            .read<AppState>()
                                            .church
                                            ?.organisation
                                            .libellePossessif ??
                                        'Mon église',
                                  radius: 18,
                                  icone: 'church',
                                ),
                                  title: Text(
                                    context
                                            .read<AppState>()
                                            .church
                                            ?.organisation
                                            .libellePossessif ??
                                  'Mon église',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: PaletteEsc.texte,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Fil privé avec le secrétariat',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: PaletteEsc.texteSecondaire,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right,
                                  size: 20,
                                  color: PaletteEsc.bleu,
                                ),
                                  onTap:
                                      () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                          builder:
                                              (_) => Scaffold(
                                      appBar: AppBarMaquette(
                                                  title: Text(
                                                    context
                                                            .read<AppState>()
                                                            .church
                                                            ?.organisation
                                                            .libellePossessif ??
                                                        'Mon église',
                                      ),
                                                ),
                                                body:
                                                    const MessagesFideleScreen(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          // Filtres sur UNE seule ligne, défilement
                          // horizontal. Compteurs gardés dans les
                          // puces, tri smart inchangé.
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final (valeur, libelle, icone) in const [
                                  ('toutes', 'Toutes', null),
                                  ('nonLues', 'Non lues', 'messenger'),
                                  ('epinglees', 'Épinglées', null),
                                  ('archivees', 'Archivées', null),
                                  ('directe', 'Directes', 'messenger'),
                                  ('groupes', 'Groupes', 'users'),
                                  ('pastorale', 'Pastorale', null),
                                ]) ...[
                                  _puceFiltre(valeur, libelle, icone),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_filtrees.isEmpty) ...[
                            // Vide compact, une ligne, jamais un
                            // grand bloc au milieu de l'écran.
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: PaletteEsc.surface,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const IconeLucide(
                                    nom: 'messenger',
                                    taille: 18,
                                    couleur: PaletteEsc.bleu,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _recherche.trim().isNotEmpty
                                          ? 'Aucun résultat'
                                          : 'Aucune conversation',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: PaletteEsc.texteSecondaire,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            for (final conversation in _affichees)
                              _ligneConversation(
                                conversation,
                                _nomAffiche(conversation),
                              ),
                            const SizedBox(height: 8),
                            Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                              children: [
                                const Spacer(),
                                if (_affichees.length < _filtrees.length)
                                  BoutonSmartFidele(
                                    label: 'Afficher plus',
                                    style: BoutonSmartStyle.secondaire,
                                    pleinLargeur: false,
                                    chiffre:
                                        _filtrees.length - _affichees.length,
                                      onPressed:
                                          () => setState(
                                            () => _limiteAffichee += 4,
                                          ),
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
    );
  }

  /// Trois points de la liste, maquette. Mes sanctions reste
  /// accessible en texte, aucune balance, aucun crayon.
  Future<void> _menuListe() async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      builder:
          (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TitreFeuilleMessagerie(
                titre: 'Messagerie',
                onFermer: () => Navigator.of(ctx).pop(),
              ),
              const SizedBox(height: 8),
              if (context.read<AppState>().isAdmin)
                LigneActionMessagerie(
                  icone: 'shield',
                  titre: 'Modération',
                  onTap: () => Navigator.of(ctx).pop('moderation'),
                ),
              LigneActionMessagerie(
                icone: 'shield',
                titre: 'Mes sanctions',
                onTap: () => Navigator.of(ctx).pop('sanctions'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choix == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) =>
                choix == 'moderation'
            ? const MessagerieModerationScreen()
            : const MesSanctionsScreen(),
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
      membres = await chargerTousLesMembres(api);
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
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TitreFeuilleMessagerie(
            titre: 'Nouvelle conversation',
            onFermer: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final (valeur, libelle) in [
                ('directe', 'Directe'),
                ('groupe_departement', 'Groupe de département'),
                (
                  'groupe_eglise',
                  context
                          .read<AppState>()
                          .church
                          ?.organisation
                          .libelleGroupe ??
                      'Groupe d’église',
                ),
              ])
                ChoiceChip(
                  label: Text(libelle),
                  selected: _type == valeur,
                  selectedColor: PaletteEsc.bleu,
                  backgroundColor: PaletteEsc.surface,
                  side: const BorderSide(color: PaletteEsc.bordure),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color:
                        _type == valeur ? PaletteEsc.blanc : PaletteEsc.texte,
                  ),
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
                    selectedColor: PaletteEsc.bleu,
                    backgroundColor: PaletteEsc.surface,
                    side: const BorderSide(color: PaletteEsc.bordure),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color:
                          _dureeType == valeur
                          ? PaletteEsc.blanc
                          : PaletteEsc.texte,
                    ),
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
              title: Text(
                context
                        .read<AppState>()
                        .church
                        ?.organisation
                        .libelleTousMembres ??
                    'Tous les membres de l’église',
              ),
              value: _tousLesMembres,
              onChanged:
                  (valeur) => setState(() => _tousLesMembres = valeur ?? false),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _type == 'directe'
                ? (context
                        .read<AppState>()
                        .church
                        ?.organisation
                        .libelleChoisissezMembre ??
                    'Choisissez un membre de votre église.')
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
                    ? Center(
                    child: Text(
                        context
                                .read<AppState>()
                                .church
                                ?.organisation
                                .libelleAucunMembre ??
                      'Aucun membre dans votre église.',
                        style: const TextStyle(fontSize: 14),
                    ),
                  )
                : ListView.builder(
                    itemCount: widget.membres.length,
                    itemBuilder: (context, index) {
                      final membre = widget.membres[index];
                      final choisi = _selection.contains(membre.id);
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: NomUneLigne(
                          texte: membre.fullName,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color: PaletteEsc.texte,
                          ),
                        ),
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
          BoutonSmartFidele(
            label: 'Créer la conversation',
            chargement: _enCours,
            onPressed: _valide && !_enCours ? _creer : null,
          ),
        ],
      ),
    );
  }
}
