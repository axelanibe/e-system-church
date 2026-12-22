import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/messagerie.dart';
import '../services/messagerie_lecture_service.dart';
import '../services/messagerie_temps_reel.dart';
import '../state/app_state.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../widgets/messagerie_esc.dart';
import 'compte_lot7_screens.dart';
import 'messagerie_signalement.dart';

/// Une conversation (T-Msg-1, spécification §6).
///
/// Bulles blanches et bleues, disposition CONNEXION PROPHÉTIQUE,
/// identité blanc et bleu e-System, zone de
/// saisie fixe en bas, cibles tactiles de 48 px minimum, champs à
/// 16 px minimum sur iPhone. Les nouveaux messages arrivent par
/// WebSocket ; quand il est coupé, l'écran rafraîchit par HTTP toutes
/// les 15 secondes et affiche « Reconnexion… ». T-Msg-4 : le bouton
/// « Signaler » ouvre la feuille de signalement de la conversation,
/// l'appui long sur une bulle propose Modifier / Supprimer (mes
/// bulles) et Signaler (toutes).
class MessagerieConversationScreen extends StatefulWidget {
  final ConversationMessagerie conversation;

  /// Titre affiché (résolu par la liste : titre ou nom de l'autre membre).
  final String titre;

  /// Identifiant de ma fiche membre, quand la liste l'a résolu.
  final String? monMembreId;

  /// Noms des membres de l'église, par identifiant.
  final Map<String, String> nomsMembres;

  const MessagerieConversationScreen({
    super.key,
    required this.conversation,
    required this.titre,
    this.monMembreId,
    this.nomsMembres = const {},
  });

  @override
  State<MessagerieConversationScreen> createState() =>
      _MessagerieConversationScreenState();
}

class _MessagerieConversationScreenState
    extends State<MessagerieConversationScreen> {
  final _saisieController = TextEditingController();
  final _defilementController = ScrollController();
  List<MessageMessagerie> _messages = [];
  bool _chargement = true;
  String? _erreur;
  bool _envoiEnCours = false;
  String? _monMembreId;
  MessagerieTempsReel? _tempsReel;
  StreamSubscription<MessageMessagerie>? _abonnementMessages;
  StreamSubscription<bool>? _abonnementEtat;
  Timer? _minuteurRepli;
  bool _connecte = false;

  /// Détail chargé pour le blocage (lot 7) : participants et état
  /// de mon blocage en conversation directe.
  ConversationMessagerie? _detail;

  /// Réactions maquette, toucher une bulle ouvre la barre
  /// ❤️ 👍 🙏, la réaction choisie paraît sous la bulle.
  /// Aucun branchement serveur de réaction n'existe, état local.
  final Map<String, String> _reactions = {};
  String? _reactionOuverte;

  @override
  void initState() {
    super.initState();
    _monMembreId = widget.monMembreId;
    _chargerDetail();
    _charger();
    _demarrerTempsReel();
  }

  @override
  void dispose() {
    _minuteurRepli?.cancel();
    _abonnementMessages?.cancel();
    _abonnementEtat?.cancel();
    _tempsReel?.deconnecter();
    _saisieController.dispose();
    _defilementController.dispose();
    super.dispose();
  }

  Future<void> _chargerDetail() async {
    try {
      final detail = await context
          .read<AppState>()
          .api
          .getConversationMessagerie(widget.conversation.id);
      if (!mounted) return;
      setState(() => _detail = detail);
    } catch (_) {
      // Le menu garde Signaler et la liste des bloqués.
    }
  }

  /// Trois points de la conversation (lot 7) : Signaler toujours,
  /// Bloquer ou Débloquer en directe, liste des bloqués.
  Future<void> _menuConversation() async {
    final detail = _detail;
    final autre =
        widget.conversation.type == 'directe' ? detail?.autreParticipant : null;
    final bloque = detail?.autreBloque ?? false;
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
                    titre: 'Conversation',
                    onFermer: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(height: 8),
                  if (autre != null)
                    LigneActionMessagerie(
                      icone: 'lock',
                      titre:
                          bloque
                              ? 'Débloquer ${autre.fullName}'
                              : 'Bloquer ${autre.fullName}',
                      sousTitre:
                          bloque
                              ? 'Cette personne pourra de nouveau vous écrire.'
                              : 'Cette personne ne pourra plus vous écrire en direct. Elle ne sera pas avertie.',
                      onTap: () => Navigator.of(ctx).pop('blocage'),
                    ),
                  LigneActionMessagerie(
                    icone: 'circle-alert',
                    titre: 'Signaler',
                    onTap: () => Navigator.of(ctx).pop('signaler'),
                  ),
                  LigneActionMessagerie(
                    icone: 'users',
                    titre: 'Utilisateurs bloqués',
                    onTap: () => Navigator.of(ctx).pop('bloques'),
                  ),
                ],
              ),
            ),
          ),
    );
    if (!mounted) return;
    if (choix == 'signaler') {
      await _signaler();
    } else if (choix == 'bloques') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const UtilisateursBloquesScreen(),
        ),
      );
      await _chargerDetail();
    } else if (choix == 'blocage' && autre != null) {
      if (!bloque) {
        final confirme = await _confirmerBlocage(autre.fullName);
        if (!confirme || !mounted) return;
      }
      await _basculerBlocage(autre.memberId, autre.fullName, bloque);
    }
  }

  /// Confirmation de blocage, feuille maquette.
  Future<bool> _confirmerBlocage(String nom) async {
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
                    titre: 'Bloquer, $nom',
                    onFermer: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(height: 8),
                  LigneActionMessagerie(
                    icone: 'lock',
                    titre: 'Bloquer la conversation',
                    onTap: () => Navigator.of(ctx).pop('bloquer'),
                  ),
                ],
              ),
            ),
          ),
    );
    return choix == 'bloquer';
  }

  Future<void> _basculerBlocage(
    String membreId,
    String nom,
    bool bloque,
  ) async {
    final api = context.read<AppState>().api;
    try {
      if (bloque) {
        await api.debloquerMembre(membreId);
      } else {
        await api.bloquerMembre(membreId);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(bloque ? '$nom est débloqué.' : '$nom est bloqué.'),
        ),
      );
      await _chargerDetail();
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _charger() async {
    final api = context.read<AppState>().api;
    try {
      final messages = await api.getMessagesConversation(
        widget.conversation.id,
      );
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _chargement = false;
        _erreur = null;
      });
      _marquerLu();
      _defilerEnBas();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = messageErreurSimple(e);
      });
    }
  }

  /// Rafraîchissement silencieux (repli HTTP) : ne remplace que les
  /// messages, sans toucher au champ de saisie.
  Future<void> _rafraichirSilencieux() async {
    if (!mounted || _tempsReel?.estConnecte == true) return;
    try {
      final messages = await context
          .read<AppState>()
          .api
          .getMessagesConversation(widget.conversation.id);
      if (!mounted) return;
      if (messages.length != _messages.length) {
        setState(() => _messages = messages);
        _marquerLu();
        _defilerEnBas();
      }
    } catch (_) {
      // Le repli suivant réessaiera.
    }
  }

  void _demarrerTempsReel() {
    final api = context.read<AppState>().api;
    final tempsReel = MessagerieTempsReel(
      baseUrl: api.baseUrl,
      jeton: () async {
        final api = context.read<AppState>().api;
        await api.assurerTicketUrl();
        return api.ticketUrl;
      },
    );
    _tempsReel = tempsReel;
    _abonnementMessages = tempsReel.messages.listen((message) {
      if (!mounted || message.conversationId != widget.conversation.id) {
        return;
      }
      // T-Msg-4 : un message déjà connu est remplacé (modification ou
      // suppression douce diffusée par WebSocket), pas ignoré.
      setState(() {
        final index = _messages.indexWhere((m) => m.id == message.id);
        if (index >= 0) {
          _messages = [..._messages]..[index] = message;
        } else {
          _messages = [..._messages, message];
        }
      });
      _marquerLu();
      _defilerEnBas();
    });
    _abonnementEtat = tempsReel.connecte.listen((connecte) {
      if (!mounted) return;
      setState(() => _connecte = connecte);
      // À la reconnexion, on reprend par HTTP ce qui a pu manquer.
      if (connecte) _rafraichirSilencieux();
    });
    tempsReel.abonner(widget.conversation.id);
    tempsReel.connecter();
    // Repli : interrogation HTTP toutes les 15 secondes tant que le
    // WebSocket est coupé.
    _minuteurRepli = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _rafraichirSilencieux(),
    );
  }

  void _marquerLu() {
    final dernier = _messages.isEmpty ? null : _messages.last.createdAt;
    MessagerieLectureService.instance.marquerLu(
      widget.conversation.id,
      dernier ?? DateTime.now(),
    );
  }

  void _defilerEnBas() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_defilementController.hasClients) return;
      _defilementController.jumpTo(
        _defilementController.position.maxScrollExtent,
      );
    });
  }

  Future<void> _envoyer() async {
    final contenu = _saisieController.text.trim();
    if (contenu.isEmpty || _envoiEnCours) return;
    setState(() => _envoiEnCours = true);
    try {
      final message = await context
          .read<AppState>()
          .api
          .envoyerMessageConversation(widget.conversation.id, content: contenu);
      if (!mounted) return;
      _saisieController.clear();
      setState(() {
        _messages = [..._messages, message];
        _monMembreId = message.senderId;
        _envoiEnCours = false;
      });
      _marquerLu();
      _defilerEnBas();
    } catch (e) {
      if (!mounted) return;
      setState(() => _envoiEnCours = false);
      showApiError(context, e);
    }
  }

  /// T-Msg-4 : signale la conversation (motif, description
  /// facultative, phrase de visibilité avant envoi).
  Future<void> _signaler() async {
    await ouvrirFeuilleSignalement(
      context,
      api: context.read<AppState>().api,
      targetType: 'conversation',
      targetId: widget.conversation.id,
    );
  }

  /// T-Msg-4 : appui long sur une bulle — Modifier / Supprimer sur
  /// mes bulles, Signaler sur toutes. Un message supprimé ne propose
  /// plus que Signaler, il n'y a plus rien à modifier.
  Future<void> _menuMessage(MessageMessagerie message, bool mien) async {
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
                    titre: 'Message',
                    onFermer: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(height: 8),
                  if (mien && !message.supprime)
                    LigneActionMessagerie(
                      icone: 'type',
                      titre: 'Modifier',
                      onTap: () => Navigator.of(ctx).pop('modifier'),
                    ),
                  if (mien && !message.supprime)
                    LigneActionMessagerie(
                      icone: 'trash-2',
                      titre: 'Supprimer',
                      onTap: () => Navigator.of(ctx).pop('supprimer'),
                    ),
                  LigneActionMessagerie(
                    icone: 'circle-alert',
                    titre: 'Signaler',
                    onTap: () => Navigator.of(ctx).pop('signaler'),
                  ),
                ],
              ),
            ),
          ),
    );
    if (!mounted) return;
    if (choix == 'modifier') {
      await _modifierMessage(message);
    } else if (choix == 'supprimer') {
      await _supprimerMessage(message);
    } else if (choix == 'signaler') {
      await ouvrirFeuilleSignalement(
        context,
        api: context.read<AppState>().api,
        targetType: 'message',
        targetId: message.id,
      );
    }
  }

  Future<void> _modifierMessage(MessageMessagerie message) async {
    final api = context.read<AppState>().api;
    final controleur = TextEditingController(text: message.content);
    final nouveau = await showDialog<String>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Modifier le message'),
            content: TextField(
              controller: controleur,
              maxLines: 4,
              maxLength: 5000,
              autofocus: true,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(controleur.text.trim()),
                child: const Text('Enregistrer'),
              ),
            ],
          ),
    );
    if (nouveau == null || nouveau.isEmpty || nouveau == message.content) {
      return;
    }
    try {
      final modifie = await api.modifierMessageConversation(
        widget.conversation.id,
        message.id,
        content: nouveau,
      );
      if (!mounted) return;
      setState(() {
        final index = _messages.indexWhere((m) => m.id == message.id);
        if (index >= 0) _messages = [..._messages]..[index] = modifie;
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimerMessage(MessageMessagerie message) async {
    final api = context.read<AppState>().api;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Supprimer ce message ?'),
            content: const Text(
              'Le message restera visible comme « Message supprimé ».',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
    );
    if (confirme != true) return;
    try {
      final supprime = await api.supprimerMessageConversation(
        widget.conversation.id,
        message.id,
      );
      if (!mounted) return;
      setState(() {
        final index = _messages.indexWhere((m) => m.id == message.id);
        if (index >= 0) _messages = [..._messages]..[index] = supprime;
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reponsesDesactivees = widget.conversation.reponsesDesactivees;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            BandeMessagerie(
              titre: widget.titre,
              avatarNom: widget.titre,
              sousTitre: libelleTypeConversation(widget.conversation.type),
              onRetour: () => Navigator.of(context).maybePop(),
              actions: [
                BoutonMessagerie44(
                  iconeMaterial: Icons.more_horiz,
                  tooltip: 'Plus d’actions',
                  onPressed: _menuConversation,
                ),
              ],
            ),
            if (!_connecte && !_chargement)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                color: PaletteEsc.surface,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconeLucide(
                      nom: 'wifi-off',
                      taille: 14,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                    SizedBox(width: 8),
                    Text('Reconnexion…', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            Expanded(
              child:
                  _chargement
                      ? const AppLoading()
                      : _erreur != null
                      ? AppError(message: _erreur!, onRetry: _charger)
                      : _messages.isEmpty
                      ? const EmptyState(
                        icon: Icons.chat_bubble_outline,
                        message: 'Aucun message',
                      )
                      : ListView.builder(
                        controller: _defilementController,
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          final mien =
                              _monMembreId != null &&
                              message.senderId == _monMembreId;
                          final nom = widget.nomsMembres[message.senderId];
                          return _Bulle(
                            message: message,
                            mien: mien,
                            nomExpediteur:
                                widget.conversation.estGroupe && !mien
                                    ? nom
                                    : null,
                            reaction: _reactions[message.id],
                            reactionOuverte: _reactionOuverte == message.id,
                            onTap:
                                () => setState(
                                  () =>
                                      _reactionOuverte =
                                          _reactionOuverte == message.id
                                              ? null
                                              : message.id,
                                ),
                            onReaction:
                                (emoji) => setState(() {
                                  if (_reactions[message.id] == emoji) {
                                    _reactions.remove(message.id);
                                  } else {
                                    _reactions[message.id] = emoji;
                                  }
                                  _reactionOuverte = null;
                                }),
                            onLongPress: () => _menuMessage(message, mien),
                          );
                        },
                      ),
            ),
            if (_detail?.autreBloque ?? false)
              Container(
                width: double.infinity,
                color: PaletteEsc.blanc,
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  12 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Conversation bloquée',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () {
                        final autre = _detail?.autreParticipant;
                        if (autre != null) {
                          _basculerBlocage(
                            autre.memberId,
                            autre.fullName,
                            true,
                          );
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(64, 48),
                        foregroundColor: PaletteEsc.bleu,
                      ),
                      child: const Text('Débloquer'),
                    ),
                  ],
                ),
              )
            else if (reponsesDesactivees)
              Container(
                width: double.infinity,
                color: PaletteEsc.blanc,
                padding: const EdgeInsets.all(12),
                child: const Text(
                  'Réponses désactivées',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              )
            else
              Padding(
                padding: EdgeInsets.fromLTRB(
                  12,
                  4,
                  12,
                  12 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: VerreMessagerie(
                  rayon: 999,
                  enfant: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _saisieController,
                            decoration: InputDecoration(
                              hintText: 'Message',
                              filled: true,
                              fillColor: Colors.transparent,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(
                                  color: PaletteEsc.bordure,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(
                                  color: PaletteEsc.bordure,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(
                                  color: PaletteEsc.bleu,
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _envoyer(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        BoutonMessagerie44(
                          icone: 'send',
                          tooltip: 'Envoyer',
                          fondBleu: true,
                          onPressed: _envoiEnCours ? null : _envoyer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Une bulle de message : bleue à droite pour mes messages,
/// blanche à gauche pour les autres, heure sous la bulle.
/// Toucher ouvre les réactions ❤️ 👍 🙏, la réaction choisie
/// paraît sous la bulle.
/// T-Msg-4 : appui long (Modifier / Supprimer / Signaler),
/// « (modifié) » quand l'auteur a modifié le message, style atténué
/// pour un message supprimé.
class _Bulle extends StatelessWidget {
  final MessageMessagerie message;
  final bool mien;
  final String? nomExpediteur;
  final String? reaction;
  final bool reactionOuverte;
  final VoidCallback? onTap;
  final ValueChanged<String>? onReaction;
  final VoidCallback? onLongPress;

  const _Bulle({
    required this.message,
    required this.mien,
    this.nomExpediteur,
    this.reaction,
    this.reactionOuverte = false,
    this.onTap,
    this.onReaction,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final heure =
        message.createdAt == null
            ? ''
            : heureCourteConversation(message.createdAt);
    final sousTitre = [
      if (heure.isNotEmpty) heure,
      if (message.estModifie) '(modifié)',
    ].join(' ');
    return Align(
      alignment: mien ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment:
                mien ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: onTap,
                onLongPress: onLongPress,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color:
                        mien
                            ? PaletteEsc.bleu
                            : PaletteEsc.blanc.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(16),
                    border:
                        mien
                            ? null
                            : Border.all(
                              color: PaletteEsc.blanc.withValues(alpha: 0.75),
                            ),
                    boxShadow:
                        mien
                            ? null
                            : const [
                              BoxShadow(
                                color: Color(0x14050505),
                                blurRadius: 18,
                                offset: Offset(0, 6),
                              ),
                            ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (nomExpediteur != null) ...[
                        Text(
                          nomExpediteur!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: PaletteEsc.bleu,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        message.content,
                        style: TextStyle(
                          fontSize: 16,
                          fontStyle:
                              message.supprime
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                          color:
                              message.supprime
                                  ? (mien
                                      ? PaletteEsc.blanc
                                      : PaletteEsc.texteSecondaire)
                                  : (mien
                                      ? PaletteEsc.blanc
                                      : PaletteEsc.texte),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (reaction != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: PaletteEsc.bordure),
                    ),
                    child: Text(
                      reaction!,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ),
              if (reactionOuverte)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: PaletteEsc.bordure),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final emoji in const ['❤️', '👍', '🙏'])
                          InkWell(
                            onTap: () => onReaction?.call(emoji),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color:
                                    reaction == emoji
                                        ? PaletteEsc.bleuPale
                                        : PaletteEsc.blanc,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 20),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (sousTitre.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                  child: Text(
                    sousTitre,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
