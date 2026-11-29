import 'package:flutter/material.dart';

/// Thème unique de e-System Church, partagé par toute l'application
/// (`lib/main.dart`). Le mode démo a été supprimé (T12) : il n'y a plus
/// de version démo.
///
/// Palette de la maquette interactive du 29 novembre 2026, appliquée
/// exactement sur ordre de Bouf (« Applique le exactement ») :
/// violet profond #2D0A5E, survol #3D127C, or #E5A910, fond #F8F6FC,
/// doux #F3EEFA, bordure #E7E1F2, texte #1A1423, atténué #5E586B,
/// succès #ECFDF3/#15803D, alerte #FFFBEB/#B45309, danger
/// #FEF2F2/#B91C1C. Elle remplace la palette du logo (#2A0059 /
/// #E8B820, tranchée le 14 novembre 2026), elle-même décidée le
/// 12 novembre 2026. Exception gardée : l'or d'attention #B8860B
/// sert aux états actifs et aux éléments d'attention, car l'or
/// ne capte pas l'attention sur fond clair. Il ne remplace pas
/// l'or foncé, qui garde les textes courants sur papier.
/// Typographies : Inter pour le corps, Plus Jakarta Sans pour les
/// titres, JetBrains Mono pour les codes et matricules. Les polices
/// sont embarquées dans le build (pubspec.yaml, fichiers TTF
/// officiels Google Fonts), sans appel réseau : le site statique et
/// l'APK les servent depuis leurs propres assets. Les tests restent
/// ainsi verts hors ligne.
///
/// Contrastes vérifiés (WCAG, textes principaux au moins 4,5:1) :
/// blanc sur violet profond 15,95:1, violet profond sur fond
/// 14,87:1, or foncé sur fond 4,72:1, texte sur fond 16,76:1,
/// atténué sur fond 6,35:1, violet profond sur or 7,61:1, texte sur
/// or (#1E1035) sur or 8,48:1, violet profond sur or clair 13,51:1,
/// rouge #B91C1C sur fond 6,03:1, vert foncé #0C5B40 sur fond
/// 7,52:1, succès #15803D sur #ECFDF3 4,76:1, alerte #B45309 sur
/// #FFFBEB 4,84:1. Blanc sur or ne vaut que 1,86:1 : jamais de
/// texte blanc sur or, le texte sur or est #1E1035 (texteSurOr).
///
/// Accessibilité (11 novembre 2026) : taille minimale 14 px, titres
/// 24 gras, sous-titres 18, corps 16, boutons 48 px de haut, champs
/// 56 px de haut, pour un doigt et pour des yeux fatigués.
class AppTheme {
  /// Violet profond, primaire : AppBar, boutons, texte principal.
  static const Color violetProfond = Color(0xFF2D0A5E);

  /// Ancien nom de [violetProfond], gardé pour compatibilité : la
  /// tranche « logo église » (autre branche) utilise encore ce nom
  /// dans mon_eglise_screen.dart et sycebnl_screen.dart, qu'elle
  /// renommera à son rebase. Sera supprimé après rebase et fusion
  /// des branches en cours.
  @Deprecated('Utiliser violetProfond')
  static const Color bleuNuit = violetProfond;

  /// Violet de survol, second arrêt des dégradés (carte membre,
  /// carte « Aujourd'hui »).
  static const Color violetSecondaire = Color(0xFF3D127C);

  /// Violet vif, second arrêt des dégradés d'avatars de la
  /// messagerie (identité propre, design couleurs messagerie).
  static const Color violetVif = Color(0xFF5A00A8);

  /// Or, accent : boutons d'action, badge « Église mère »,
  /// détails.
  static const Color or = Color(0xFFE5A910);

  /// Or foncé, accent secondaire, texte sur papier 4,68:1.
  static const Color orFonce = Color(0xFF8A6A12);

  /// Or d'attention, états actifs et éléments d'attention sur fond
  /// clair (maquette de refonte, 13 novembre 2026). Contraste
  /// 3,03:1 sur papier : icônes et bordures seulement, jamais le
  /// corps de texte ni les libellés de navigation (T13, D03 : les
  /// libellés actifs utilisent l'or foncé, 5,06:1 sur blanc).
  static const Color orAttention = Color(0xFFB8860B);

  /// Or clair, fonds doux (badge « Église mère », indicateurs).
  static const Color orClair = Color(0xFFF7ECC8);

  /// Texte sur or : le texte des badges et boutons dorés, jamais
  /// du blanc sur or (1,86:1). Contraste 8,48:1 sur or.
  static const Color texteSurOr = Color(0xFF1E1035);

  /// Fond de page, fond des écrans.
  static const Color fondPapier = Color(0xFFF8F6FC);

  /// Fond doux : tuiles d'indicateurs, pastilles, badges neutres.
  static const Color fondDoux = Color(0xFFF3EEFA);

  /// Bordures claires, champs et cartes.
  static const Color bordure = Color(0xFFE7E1F2);

  /// Texte principal sur fond clair (maquette, 29 novembre 2026).
  static const Color textePrincipal = Color(0xFF1A1423);

  /// Texte secondaire atténué sur fond clair.
  static const Color texteSecondaire = Color(0xFF5E586B);

  /// Rouge, erreurs et alertes seulement, sur fond 6,03:1.
  static const Color rougeErreur = Color(0xFFB91C1C);

  /// Fond des badges de succès (maquette, 29 novembre 2026).
  static const Color fondSucces = Color(0xFFECFDF3);

  /// Texte des badges de succès, 4,76:1 sur [fondSucces].
  static const Color texteSucces = Color(0xFF15803D);

  /// Fond des badges d'alerte (maquette, 29 novembre 2026).
  static const Color fondAlerte = Color(0xFFFFFBEB);

  /// Texte des badges d'alerte, 4,84:1 sur [fondAlerte].
  static const Color texteAlerte = Color(0xFFB45309);

  /// Fond des badges de danger (maquette, 29 novembre 2026).
  static const Color fondDanger = Color(0xFFFEF2F2);

  /// Vert foncé lisible sur fond clair (remplace le vert vif).
  static const Color vertFonce = Color(0xFF0C5B40);

  /// Bleu foncé lisible sur fond clair (remplace le bleu vif).
  static const Color bleuFonce = Color(0xFF1B4F72);

  /// Style mono pour les codes et matricules.
  static const TextStyle styleCode =
      TextStyle(fontFamily: 'JetBrainsMono', fontSize: 14, color: violetProfond);

  static ThemeData get theme => themePourFacteur(1.0);

  /// Thème pour un facteur de taille de texte : les tailles du thème ne
  /// sont pas mises à l'échelle ici, c'est la mise à l'échelle globale
  /// (textScaler, main.dart) qui les multiplie, y compris les tailles
  /// écrites en dur dans les écrans. Seul le texte saisi fait exception :
  /// le style des champs est `bodyLarge`, et sa taille est compensée pour
  /// que le texte tapé rende 16 px minimum une fois mis à l'échelle,
  /// sinon Safari sur iPhone zoome à la saisie et le zoom reste après
  /// (leçon durable du projet, connexion). À Petit (0,9) : 17,8 px dans
  /// le thème, 16 px rendus. À Grand et Très grand, 16 px dans le thème,
  /// donc un texte saisi plus grand que 16 px rendus.
  static ThemeData themePourFacteur(double facteur) {
    final tailleSaisie = facteur <= 1 ? 16 / facteur : 16.0;
    const titres = TextStyle(
      fontFamily: 'PlusJakartaSans',
      fontWeight: FontWeight.bold,
      color: violetProfond,
    );
    const corps = TextStyle(fontFamily: 'Inter', color: violetProfond);
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: violetProfond,
        primary: violetProfond,
        onPrimary: Colors.white,
        secondary: or,
        tertiary: orFonce,
        surface: Colors.white,
        onSurface: violetProfond,
        error: rougeErreur,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: fondPapier,
      appBarTheme: const AppBarTheme(
        backgroundColor: violetProfond,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        shadowColor: const Color(0x1A2D0A5E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: bordure),
        ),
      ),
      // Puces de filtre : sélection violet profond, texte blanc, coche or,
      // pour que l'actif se voie au premier coup d'œil. Non
      // sélectionnée : blanche, bordure claire, texte violet profond.
      chipTheme: const ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: violetProfond,
        checkmarkColor: or,
        labelStyle: TextStyle(
            fontFamily: 'Inter', fontSize: 12.5, color: violetProfond),
        secondaryLabelStyle: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12.5,
            color: Colors.white,
            fontWeight: FontWeight.bold),
        side: BorderSide(color: bordure),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: or,
        unselectedLabelColor: Colors.white,
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          fontWeight: FontWeight.bold,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: or, width: 3),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
      ),
      // Barre du bas : l'onglet actif se voit au premier coup d'œil,
      // pastille or, icône violet profond, libellé or foncé gras.
      // Contrastes recalculés (T13, D03, WCAG 2.2 AA, fond blanc) :
      // actif or foncé #8A6A12 = 5,06:1 ; inactif violet profond à 75 % =
      // 7,37:1. L'or d'attention (3,25:1 à 11 px) et le violet profond à
      // 55 % (3,79:1) n'atteignent pas les 4,5:1 exigés pour du
      // texte de 11 px, qui n'est pas du « grand texte ».
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: or,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? violetProfond
                : violetProfond.withValues(alpha: 0.75),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Inter',
            fontSize: 10.5,
            fontWeight:
                selected ? FontWeight.bold : FontWeight.normal,
            color: selected
                ? orFonce
                : violetProfond.withValues(alpha: 0.75),
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Colors.white,
        indicatorColor: or,
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: Colors.white,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: or,
        foregroundColor: violetProfond,
      ),
      // Titres 24 gras, sous-titres 18, corps 16, aide 14, jamais
      // moins de 14 pour le corps. Les pastilles (12,5), onglets
      // (13,5), barre du bas (10,5) et boutons (13,5) suivent la
      // maquette, tailles par taille (2e tour, précision d'Axel).
      textTheme: TextTheme(
        headlineSmall: titres.copyWith(fontSize: 24),
        titleLarge: titres.copyWith(fontSize: 18),
        titleMedium: const TextStyle(
            fontFamily: 'PlusJakartaSans', fontSize: 18, color: violetProfond),
        // Style des champs de saisie (Material 3) : taille compensée
        // (voir themePourFacteur), jamais moins de 16 px rendus.
        bodyLarge: TextStyle(
            fontFamily: 'Inter',
            fontSize: tailleSaisie,
            color: violetProfond),
        bodyMedium: corps.copyWith(fontSize: 16),
        bodySmall: const TextStyle(
            fontFamily: 'Inter', fontSize: 14, color: violetProfond),
        labelLarge: const TextStyle(
            fontFamily: 'Inter', fontSize: 13.5, color: violetProfond),
        labelSmall: const TextStyle(
            fontFamily: 'JetBrainsMono', fontSize: 12, color: violetProfond),
      ),
      // Boutons 48 px de haut, taille minimale pour un doigt.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: violetProfond,
          foregroundColor: Colors.white,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: violetProfond,
          side: const BorderSide(color: violetProfond),
        ),
      ),
      // Champs 56 px de haut, coins 16 px, pour un doigt et pour
      // des yeux fatigués. Taille minimale 14 px partout.
      inputDecorationTheme: const InputDecorationTheme(
        constraints: BoxConstraints(minHeight: 56),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: bordure),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: bordure),
        ),
      ),
    );
  }

  /// Thème de l'espace membres (refonte validée le 24 novembre 2026) :
  /// la palette membre remplace celle du logo, sans toucher au thème
  /// global (l'espace admin garde ses couleurs). Appliqué par la
  /// coquille fidèle, il descend aux écrans poussés depuis elle
  /// (Bible, Carte, Cotisations, Journal, Messagerie).
  static ThemeData themeMembre(ThemeData base) {
    final scheme = base.colorScheme.copyWith(
      primary: PaletteMembre.violetRoyal,
      onPrimary: Colors.white,
      secondary: PaletteMembre.or,
      tertiary: PaletteMembre.orTexte,
      surface: Colors.white,
      onSurface: PaletteMembre.texte,
      error: rougeErreur,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: PaletteMembre.fond,
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        shadowColor: const Color(0x1A2E0B54),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: const BorderSide(color: PaletteMembre.bordure),
        ),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: PaletteMembre.violetRoyal,
        foregroundColor: Colors.white,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: PaletteMembre.or,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? PaletteMembre.violetRoyal
                : PaletteMembre.texteSecondaire,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Inter',
            fontSize: 10.5,
            fontWeight:
                selected ? FontWeight.bold : FontWeight.normal,
            color: selected
                ? PaletteMembre.violetRoyal
                : PaletteMembre.texteSecondaire,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: PaletteMembre.violetRoyal,
          foregroundColor: Colors.white,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: PaletteMembre.violetRoyal,
          side: const BorderSide(color: PaletteMembre.violetRoyal),
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: PaletteMembre.bordure),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: PaletteMembre.bordure),
        ),
      ),
    );
  }
}

/// Espacements verrouillés du design system : grille de 4 px, tous les
/// espacements de l'application doivent être pris dans cette échelle,
/// jamais une valeur libre.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// Rayons verrouillés du design system : 8 pour les petits contrôles,
/// 12 pour les cartes compactes et les tuiles, 16 pour les cartes
/// principales, 999 pour les pastilles, badges et avatars circulaires.
abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

/// Tailles de police verrouillées du design system : toute taille de
/// texte doit être prise dans cette échelle. Les valeurs 11,5, 12,5 et
/// 13,5 sont intentionnelles, elles viennent de la maquette voulue par
/// Axel. Éviter tout texte courant sous 11 px.
abstract final class AppFontSizes {
  static const double s10 = 10;
  static const double s11 = 11;
  static const double s11_5 = 11.5;
  static const double s12 = 12;
  static const double s12_5 = 12.5;
  static const double s13 = 13;
  static const double s13_5 = 13.5;
  static const double s14 = 14;
  static const double s16 = 16;
  static const double s18 = 18;
  static const double s20 = 20;
  static const double s24 = 24;
}

/// Palette de la refonte de l'espace membres, validée par Axel le
/// 24 novembre 2026 sur la maquette interactive (espace membre
/// seulement, l'espace admin garde la palette du logo) : violet
/// royal #2E0B54, accent #4C1685, or #F5B81C, or texte #B47B00,
/// fond #F7F6FA, cartes blanches bordure #EAE6F2, surface douce
/// #F2ECF9, texte #181222, texte secondaire #645B73. Le second arrêt
/// du dégradé du héros (#45127A) vient de la maquette.
abstract final class PaletteMembre {
  static const Color violetRoyal = Color(0xFF2E0B54);
  static const Color accent = Color(0xFF4C1685);
  static const Color degradeSecondaire = Color(0xFF45127A);
  static const Color or = Color(0xFFF5B81C);
  static const Color orTexte = Color(0xFFB47B00);
  static const Color fond = Color(0xFFF7F6FA);
  static const Color bordure = Color(0xFFEAE6F2);
  static const Color surfaceDouce = Color(0xFFF2ECF9);
  static const Color texte = Color(0xFF181222);
  static const Color texteSecondaire = Color(0xFF645B73);

  /// Or clair sur dégradé violet, pour le badge « Église mère »
  /// et les accents dorés du héros.
  static const Color orSurViolet = Color(0xFFFFD968);
}
