import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Icônes SVG de l'espace admin, extraites de la maquette ESC
/// (Maquette_interactive_e-System_Church__ESC.html, sha256 593b1e1c) :
/// Heroicons outline 24x24, fill none, stroke currentColor, linecap
/// et linejoin round ; plus et fermer en stroke-width 2.5, les autres
/// en 2. L'attribut class (positions Tailwind) n'est pas repris : la
/// taille et la couleur viennent du widget [IconeAdmin].
///
/// Ajouts Lucide (maquette Charismatic, 6 déc. 2026) : `copie`,
/// `cle`, `message` (message-circle, lot Code fidèle), `calendar`,
/// `map-pin`, `image`, `arrow-left`, et `plus` / `fermer` (x) qui
/// remplacent leurs équivalents Heroicons, géométrie identique
/// (lot Activités) ; `message-circle`, `send`, `users`,
/// `user-check`, `sparkles`, `heart-handshake`, `wallet`,
/// `church`, `video` (lot Modales) ; `copy`, `refresh-cw`,
/// `network`, `chevron-right`, `check`, et `recherche` remplacée
/// par son tracé Lucide (lot Mes annexes). La maquette n'utilise
/// que des SVG Lucide : toute icône ajoutée ou modifiée est une
/// icône Lucide, jamais un MaterialIcons de remplacement. Tracés
/// Lucide 24x24, fill none, stroke currentColor, stroke-width 2,
/// extrémités rondes, repris de lucide-static (`copy`),
/// lucide-vue-next (`key`), lucide-solid (`message-circle`) et du
/// paquet `lucide_icons_flutter` 4.0.3.
abstract final class IconesAdmin {
  IconesAdmin._();

  static const String menu = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M4 6h16M4 12h16M4 18h12" /> </svg>';

  static const String plus = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M5 12h14" /> <path stroke-linecap="round" stroke-linejoin="round" d="M12 5v14" /> </svg>';

  /// Lucide `calendar`.
  static const String calendar = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M8 2v3" /> <path stroke-linecap="round" stroke-linejoin="round" d="M16 2v3" /> <rect x="3" y="3" width="18" height="18" rx="2" stroke-linecap="round" stroke-linejoin="round" /> <path stroke-linecap="round" stroke-linejoin="round" d="M3 9h18" /> </svg>';

  /// Lucide `map-pin`.
  static const String mapPin = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0" /> <circle cx="12" cy="10" r="3" stroke-linecap="round" stroke-linejoin="round" /> </svg>';

  /// Lucide `image`.
  static const String image = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <rect width="18" height="18" x="3" y="3" rx="2" ry="2" stroke-linecap="round" stroke-linejoin="round" /> <circle cx="9" cy="9" r="2" stroke-linecap="round" stroke-linejoin="round" /> <path stroke-linecap="round" stroke-linejoin="round" d="m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21" /> </svg>';

  /// Lucide `arrow-left` (retour des feuilles modales et des écrans).
  static const String arrowLeft = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="m12 19-7-7 7-7" /> <path stroke-linecap="round" stroke-linejoin="round" d="M19 12H5" /> </svg>';

  /// Lucide message-circle (messagerie).
  static const String messageCircle = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719" /> </svg>';

  /// Lucide send (messagerie, envoi).
  static const String send = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M10.03 15.76a3 3 0 0 0-1.8-1.8l-5.71-2.08a1 1 0 0 1 .1-1.8l17-7a1 1 0 0 1 1.3 1.3l-7 17a1 1 0 0 1-1.86-.04z" /> <path stroke-linecap="round" stroke-linejoin="round" d="M20.7 3.3 9.34 14.66" /> </svg>';

  /// Lucide users (carte Membres du tableau de bord, maquette).
  static const String users = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" /> <path stroke-linecap="round" stroke-linejoin="round" d="M16 3.128a4 4 0 0 1 0 7.744" /> <path stroke-linecap="round" stroke-linejoin="round" d="M22 21v-2a4 4 0 0 0-3-3.87" /> <circle cx="9" cy="7" r="4" /> </svg>';

  /// Lucide user-check (carte Présences du tableau de bord, maquette).
  static const String userCheck = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="m16 11 2 2 4-4" /> <path stroke-linecap="round" stroke-linejoin="round" d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" /> <circle cx="9" cy="7" r="4" /> </svg>';

  /// Lucide sparkles (carte Visiteurs du tableau de bord, maquette).
  static const String sparkles = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M11.017 2.814a1 1 0 0 1 1.966 0l1.051 5.558a2 2 0 0 0 1.594 1.594l5.558 1.051a1 1 0 0 1 0 1.966l-5.558 1.051a2 2 0 0 0-1.594 1.594l-1.051 5.558a1 1 0 0 1-1.966 0l-1.051-5.558a2 2 0 0 0-1.594-1.594l-5.558-1.051a1 1 0 0 1 0-1.966l5.558-1.051a2 2 0 0 0 1.594-1.594z" /> <path stroke-linecap="round" stroke-linejoin="round" d="M20 2v4" /> <path stroke-linecap="round" stroke-linejoin="round" d="M22 4h-4" /> <circle cx="4" cy="20" r="2" /> </svg>';

  /// Lucide heart-handshake (carte Nouveaux membres, maquette).
  static const String heartHandshake = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M19.414 14.414C21 12.828 22 11.5 22 9.5a5.5 5.5 0 0 0-9.591-3.676.6.6 0 0 1-.818.001A5.5 5.5 0 0 0 2 9.5c0 2.3 1.5 4 3 5.5l5.535 5.362a2 2 0 0 0 2.879.052 2.12 2.12 0 0 0-.004-3 2.124 2.124 0 1 0 3-3 2.124 2.124 0 0 0 3.004 0 2 2 0 0 0 0-2.828l-1.881-1.882a2.41 2.41 0 0 0-3.409 0l-1.71 1.71a2 2 0 0 1-2.828 0 2 2 0 0 1 0-2.828l2.823-2.762" /> </svg>';

  /// Lucide wallet (finances, en réserve pour le lot d’audit).
  static const String wallet = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1" /> <path stroke-linecap="round" stroke-linejoin="round" d="M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4" /> </svg>';

  /// Lucide church (action rapide Nouveau culte du tableau de bord).
  static const String church = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M10 9h4" /> <path stroke-linecap="round" stroke-linejoin="round" d="M12 7v5" /> <path stroke-linecap="round" stroke-linejoin="round" d="M14 21v-3a2 2 0 0 0-4 0v3" /> <path stroke-linecap="round" stroke-linejoin="round" d="m18 9 3.52 2.147a1 1 0 0 1 .48.854V19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2v-6.999a1 1 0 0 1 .48-.854L6 9" /> <path stroke-linecap="round" stroke-linejoin="round" d="M6 21V7a1 1 0 0 1 .376-.782l5-3.999a1 1 0 0 1 1.249.001l5 4A1 1 0 0 1 18 7v14" /> </svg>';

  /// Lucide video (culte en direct, en réserve pour le lot d’audit).
  static const String video = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="m16 13 5.223 3.482a.5.5 0 0 0 .777-.416V7.87a.5.5 0 0 0-.752-.432L16 10.5" /> <rect x="2" y="6" width="14" height="12" rx="2" /> </svg>';

  // Lucide « search » (lucide-static) : remplace le tracé Heroicons.
  static const String recherche = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <circle cx="11" cy="11" r="8" stroke-linecap="round" stroke-linejoin="round" /> <path stroke-linecap="round" stroke-linejoin="round" d="m21 21-4.3-4.3" /> </svg>';

  // Lucide « copy » (lucide-static), lot Mes annexes rangée.
  static const String copy = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <rect width="14" height="14" x="8" y="8" rx="2" ry="2" stroke-linecap="round" stroke-linejoin="round" /> <path stroke-linecap="round" stroke-linejoin="round" d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2" /> </svg>';

  // Lucide « refresh-cw » (lucide-static), lot Mes annexes rangée.
  static const String refreshCw = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8" /> <path stroke-linecap="round" stroke-linejoin="round" d="M21 3v5h-5" /> <path stroke-linecap="round" stroke-linejoin="round" d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16" /> <path stroke-linecap="round" stroke-linejoin="round" d="M8 16H3v5" /> </svg>';

  // Lucide « network » (lucide-static), lot Mes annexes rangée.
  static const String network = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <rect width="6" height="6" x="16" y="16" rx="1" stroke-linecap="round" stroke-linejoin="round" /> <rect width="6" height="6" x="2" y="16" rx="1" stroke-linecap="round" stroke-linejoin="round" /> <rect width="6" height="6" x="9" y="2" rx="1" stroke-linecap="round" stroke-linejoin="round" /> <path stroke-linecap="round" stroke-linejoin="round" d="M5 16v-3a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v3m-7-4V8" /> </svg>';

  // Lucide « chevron-right » (lucide-static), lot Mes annexes rangée.
  static const String chevronRight = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="m9 18 6-6-6-6" /> </svg>';

  // Lucide « check » (lucide-static), lot Mes annexes rangée.
  static const String check = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M20 6 9 17l-5-5" /> </svg>';

  static const String utilisateurs = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M18 18.72a9.094 9.094 0 003.741-.479 3 3 0 00-4.682-2.72m.94 3.198l.001.031c0 .225-.012.447-.037.666A11.944 11.944 0 0112 21c-2.17 0-4.207-.576-5.963-1.584A6.062 6.062 0 016 18.719m12 0a5.971 5.971 0 00-.941-3.197m0 0A5.995 5.995 0 0012 12.75a5.995 5.995 0 00-5.058 2.772m0 0a3 3 0 00-4.681 2.72 8.986 8.986 0 003.74.477m.94-3.197a5.971 5.971 0 00-.94 3.197M15 6.75a3 3 0 11-6 0 3 3 0 016 0zm6 3a2.25 2.25 0 11-4.5 0 2.25 2.25 0 014.5 0zm-13.5 0a2.25 2.25 0 11-4.5 0 2.25 2.25 0 014.5 0z" /> </svg>';

  static const String accueil = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M2.25 12l8.954-8.955c.44-.439 1.152-.439 1.591 0L21.75 12M4.5 9.75v10.125c0 .621.504 1.125 1.125 1.125H9.75v-4.875c0-.621.504-1.125 1.125-1.125h2.25c.621 0 1.125.504 1.125 1.125V21h4.125c.621 0 1.125-.504 1.125-1.125V9.75M8.25 21h8.25" /> </svg>';

  static const String anniversaire = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M12 8.25v-1.5m0 1.5c-1.355 0-2.697.056-4.024.166C6.845 8.51 6 9.473 6 10.608v2.513m6-4.87c1.355 0 2.697.055 4.024.165C17.155 8.51 18 9.473 18 10.608v2.513m-3-4.87v-1.5m-6 1.5v-1.5m12 9.75l-1.5.75a3.354 3.354 0 01-3 0 3.354 3.354 0 00-3 0 3.354 3.354 0 01-3 0 3.354 3.354 0 00-3 0 3.354 3.354 0 01-3 0L3 16.5m15-3.38a48.474 48.474 0 00-6-.37c-2.032 0-4.034.125-6 .37m12 0c.39.049.777.102 1.163.16 1.07.16 1.837 1.094 1.837 2.175v5.17c0 .62-.504 1.124-1.125 1.124H4.125A1.125 1.125 0 013 20.625v-5.17c0-1.08.768-2.014 1.837-2.174A47.78 47.78 0 016 13.12M12.265 3.11a.375.375 0 11-.53 0L12 2.845l.265.265zm-3 0a.375.375 0 11-.53 0L9 2.845l.265.265zm6 0a.375.375 0 11-.53 0L15 2.845l.265.265z" /> </svg>';

  static const String grille = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M3.75 6A2.25 2.25 0 016 3.75h2.25A2.25 2.25 0 0110.5 6v2.25a2.25 2.25 0 01-2.25 2.25H6a2.25 2.25 0 01-2.25-2.25V6zM3.75 15.75A2.25 2.25 0 016 13.5h2.25a2.25 2.25 0 012.25 2.25V18a2.25 2.25 0 01-2.25 2.25H6A2.25 2.25 0 013.75 18v-2.25zM13.5 6a2.25 2.25 0 012.25-2.25H18A2.25 2.25 0 0120.25 6v2.25A2.25 2.25 0 0118 10.5h-2.25a2.25 2.25 0 01-2.25-2.25V6zM13.5 15.75a2.25 2.25 0 012.25-2.25H18a2.25 2.25 0 012.25 2.25V18A2.25 2.25 0 0118 20.25h-2.25A2.25 2.25 0 0113.5 18v-2.25z" /> </svg>';

  static const String membres = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M15 19.128a9.38 9.38 0 002.625.372 9.337 9.337 0 004.121-.952 4.125 4.125 0 00-7.533-2.493M15 19.128v-.003c0-1.113-.285-2.16-.786-3.07M15 19.128v.106A12.318 12.318 0 018.624 21c-2.331 0-4.512-.645-6.374-1.766l-.001-.109a6.375 6.375 0 0111.964-3.07M12 6.375a3.375 3.375 0 11-6.75 0 3.375 3.375 0 016.75 0zm8.25 2.25a2.625 2.625 0 11-5.25 0 2.625 2.625 0 015.25 0z" /> </svg>';

  static const String portefeuille = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M21 12a2.25 2.25 0 00-2.25-2.25H15a3 3 0 11-6 0H5.25A2.25 2.25 0 003 12m18 0v6a2.25 2.25 0 01-2.25 2.25H5.25A2.25 2.25 0 013 18v-6m18 0V9M3 12V9m18 0a2.25 2.25 0 00-2.25-2.25H5.25A2.25 2.25 0 003 9m18 0V6a2.25 2.25 0 00-2.25-2.25H5.25A2.25 2.25 0 003 6v3" /> </svg>';

  static const String cube = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M6.429 9.75L2.25 12l4.179 2.25m0-4.5l5.571 3 5.571-3m-11.142 0L2.25 7.5 12 2.25l9.75 5.25-4.179 2.25m0 0L21.75 12l-4.179 2.25m0 0l4.179 2.25L12 21.75 2.25 16.5l4.179-2.25m11.142 0l-5.571 3-5.571-3" /> </svg>';

  static const String discussion = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M8.625 12a.375.375 0 11-.75 0 .375.375 0 01.75 0zm0 0H8.25m4.125 0a.375.375 0 11-.75 0 .375.375 0 01.75 0zm0 0H12m4.125 0a.375.375 0 11-.75 0 .375.375 0 01.75 0zm0 0h-.375M21 12c0 4.556-4.03 8.25-9 8.25a9.764 9.764 0 01-2.555-.337A5.972 5.972 0 015.41 20.97a5.969 5.969 0 01-.474-.065 4.48 4.48 0 00.978-2.025c.09-.457-.133-.901-.467-1.226C3.93 16.178 3 14.189 3 12c0-4.556 4.03-8.25 9-8.25s9 3.694 9 8.25z" /> </svg>';

  static const String fermer = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M18 6 6 18" /> <path stroke-linecap="round" stroke-linejoin="round" d="m6 6 12 12" /> </svg>';

  /// Lucide `copy` : deux rectangles superposés (lucide-static).
  static const String copie = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <rect width="14" height="14" x="8" y="8" rx="2" ry="2" /> <path stroke-linecap="round" stroke-linejoin="round" d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2" /> </svg>';

  /// Lucide `key` : anneau et tige crantée (lucide-vue-next).
  static const String cle = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <circle cx="7.5" cy="15.5" r="5.5" /> <path stroke-linecap="round" stroke-linejoin="round" d="m21 2-9.6 9.6" /> <path stroke-linecap="round" stroke-linejoin="round" d="m15.5 7.5 3 3L22 7l-3-3" /> </svg>';

  /// Lucide `message-circle` : bulle ronde (lucide-solid). La
  /// maquette l'utilise pour la messagerie ; pas de `phone` dans
  /// la maquette, c'est donc cette bulle qui porte le contact.
  static const String message = '<svg fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"> <path stroke-linecap="round" stroke-linejoin="round" d="M7.9 20A9 9 0 1 0 4 16.1L2 22Z" /> </svg>';

  /// Accès par nom, utilisé par [IconeAdmin].
  static const Map<String, String> parNom = {
    'menu': menu,
    'plus': plus,
    'calendar': calendar,
    'map-pin': mapPin,
    'image': image,
    'arrow-left': arrowLeft,
    'recherche': recherche,
    'utilisateurs': utilisateurs,
    'accueil': accueil,
    'anniversaire': anniversaire,
    'grille': grille,
    'membres': membres,
    'portefeuille': portefeuille,
    'cube': cube,
    'discussion': discussion,
    'fermer': fermer,
    'copie': copie,
    'cle': cle,
    'message': message,
    'message-circle': messageCircle,
    'send': send,
    'users': users,
    'user-check': userCheck,
    'sparkles': sparkles,
    'heart-handshake': heartHandshake,
    'wallet': wallet,
    'church': church,
    'video': video,
    'copy': copy,
    'refresh-cw': refreshCw,
    'network': network,
    'chevron-right': chevronRight,
    'check': check,
  };
}

/// Icône SVG admin : [nom] parmi [IconesAdmin.parNom], [couleur]
/// (currentColor du SVG) et [taille] en px. Sans couleur, reprend
/// la couleur de l'[IconTheme] ambiant, comme [Icon].
class IconeAdmin extends StatelessWidget {
  const IconeAdmin({
    super.key,
    required this.nom,
    this.couleur,
    this.taille = 24,
  });

  final String nom;
  final Color? couleur;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final svg = IconesAdmin.parNom[nom];
    assert(svg != null, 'Icône admin inconnue : $nom');
    if (svg == null) return SizedBox.square(dimension: taille);
    final couleurFinale = couleur ??
        IconTheme.of(context).color ??
        Theme.of(context).iconTheme.color;
    return SvgPicture.string(
      svg,
      width: taille,
      height: taille,
      colorFilter: couleurFinale == null
          ? null
          : ColorFilter.mode(couleurFinale, BlendMode.srcIn),
    );
  }
}
