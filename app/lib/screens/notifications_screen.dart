import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/confiance.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import 'settings_screen.dart';

/// T11 — Notifications : boîte d'envoi (push et SMS), création, envoi,
/// et paramètres du fournisseur. Aucun fournisseur n'est branché :
/// tant qu'Axel n'a pas choisi de fournisseur, l'envoi reste en
/// attente et rien ne part. La clé du fournisseur se saisit
/// uniquement dans Réglages et confidentialité, jamais ici.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  ParametresConfiance? _parametres;
  List<NotificationConfiance> _notifications = [];
  bool _chargement = true;
  String? _erreur;
  String? _message;

  final _titreController = TextEditingController();
  final _messageController = TextEditingController();
  String _canal = 'push';

  /// Destinataires (maquette, écran 16) : « Tous les membres » seul
  /// choix pour l'instant, la création ne cible pas un membre.
  String _destinataires = 'tous';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _titreController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final parametres = await api.getParametresConfiance();
      final notifications = await api.getNotifications();
      if (!mounted) return;
      setState(() {
        _parametres = parametres;
        _notifications = notifications;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurSimple(e);
        _chargement = false;
      });
    }
  }

  Future<void> _creer() async {
    final titre = _titreController.text.trim();
    final message = _messageController.text.trim();
    if (titre.isEmpty || message.isEmpty) {
      setState(() => _erreur = 'Titre et message obligatoires.');
      return;
    }
    try {
      final notification = await context.read<AppState>().api.createNotification(
            canal: _canal,
            titre: titre,
            message: message,
          );
      if (!mounted) return;
      setState(() {
        _notifications = [notification, ..._notifications];
        _titreController.clear();
        _messageController.clear();
        _message = 'Notification créée en file.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _envoyer(NotificationConfiance notification) async {
    try {
      final miseAJour =
          await context.read<AppState>().api.envoyerNotification(notification.id);
      if (!mounted) return;
      setState(() {
        _notifications = _notifications
            .map((n) => n.id == miseAJour.id ? miseAJour : n)
            .toList();
        _message = miseAJour.statut == 'envoyee'
            ? 'Notification envoyée.'
            : 'Envoi impossible : ${miseAJour.erreur ?? 'fournisseur non configuré'}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: _chargement
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _charger,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Maquette, écran 16 : phrase d'intro.
                  Text(
                    'Envoyer des notifications aux membres, via le '
                    'fournisseur configuré.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_erreur != null)
                    Card(
                      color: PaletteAdmin.rouge.withValues(alpha: 0.08),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_erreur!),
                      ),
                    ),
                  if (_message != null)
                    Card(
                      color: PaletteAdmin.vert.withValues(alpha: 0.08),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_message!),
                      ),
                    ),
                  // Maquette, écran 16 : ligne Fournisseur cliquable
                  // vers Réglages, où se saisit la clé API. Aucune
                  // clé ne se saisit ici.
                  const SectionTitle(title: 'Fournisseur'),
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: PaletteAdmin.orClair,
                        child: IconeLucide(nom: 'bell',
                            couleur: PaletteAdmin.ambre),
                      ),
                      title: const Text(
                        'Fournisseur',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                      subtitle: Text(
                        _parametres?.notificationsConfigurees == true
                            ? 'Fournisseur configuré : ${_parametres!.notificationFournisseur ?? ''}.\n•••••••• — chiffrée, jamais affichée en clair.'
                            : 'Aucun fournisseur configuré — clé API dans Réglages',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: const IconeLucide(nom: 'chevron-right'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SectionTitle(title: 'Nouvelle notification'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: _destinataires,
                            decoration: const InputDecoration(
                              labelText: 'Destinataires',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'tous',
                                  child: Text('Tous les membres', style: TextStyle(fontSize: 13.5))),
                            ],
                            onChanged: (valeur) {
                              if (valeur != null) {
                                setState(() => _destinataires = valeur);
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: _canal,
                            decoration: const InputDecoration(
                              labelText: 'Canal',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'push', child: Text('Push', style: TextStyle(fontSize: 13.5))),
                              DropdownMenuItem(
                                  value: 'sms', child: Text('SMS', style: TextStyle(fontSize: 13.5))),
                            ],
                            onChanged: (valeur) {
                              if (valeur != null) {
                                setState(() => _canal = valeur);
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _titreController,
                            decoration: const InputDecoration(
                              labelText: 'Titre',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _messageController,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Message',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _creer,
                            child: const Text('Créer la notification', style: TextStyle(fontSize: 13.5)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SectionTitle(title: 'Boîte d’envoi'),
                  if (_notifications.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Aucune notification.', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  for (final notification in _notifications)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: PaletteAdmin.orClair,
                          child: Icon(
                            notification.canal == 'sms'
                                ? Icons.sms_outlined
                                : Icons.notifications_outlined,
                            color: PaletteAdmin.ambre,
                          ),
                        ),
                        title: Text(notification.titre, style: const TextStyle(fontSize: 13.5)),
                        subtitle: Text(
                          '${notification.canalLabel} · ${notification.statutLabel} · ${formatDateTime(notification.createdAt)}'
                          '${notification.erreur == null ? '' : '\n${notification.erreur}'}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        isThreeLine: notification.erreur != null,
                        trailing: notification.statut == 'en_attente'
                            ? TextButton(
                                onPressed: () => _envoyer(notification),
                                child: const Text('Envoyer', style: TextStyle(fontSize: 13.5)),
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ),
    ));
  }
}
