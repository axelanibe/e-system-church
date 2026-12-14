import 'package:flutter/material.dart';

/// Identité unique e-System Church, refonte complète lot 1.
///
/// Blanc pur, bleu Facebook seul accent, texte presque noir, gris
/// secondaire, surface grise claire, bouton secondaire gris, bordure
/// grise. Aucun vert, aucun or, aucun jaune, aucun violet dans les
/// thèmes et les coquilles. Les anciens noms de jetons restent comme
/// alias de compatibilité pour les écrans métier des lots suivants,
/// avec les nouvelles valeurs, pour ne pas réécrire ces écrans ici.
abstract final class PaletteEsc {
  static const Color blanc = Color(0xFFFFFFFF);
  static const Color bleu = Color(0xFF1877F2);

  /// Bleu profond réservé à la carte Chaîne de prière de
  /// l'accueil membre. Jamais un accent général.
  static const Color bleuProfond = Color(0xFF0B3D91);
  static const Color bleuFonce = Color(0xFF1463CC);
  static const Color bleuPale = Color(0xFFEAF2FE);
  static const Color ligne = Color(0xFFE4E6EB);
  static const Color texte = Color(0xFF050505);
  static const Color texteSecondaire = Color(0xFF65676B);
  static const Color surface = Color(0xFFF0F2F5);
  static const Color boutonSecondaire = Color(0xFFE4E6EB);
  static const Color bordure = Color(0xFFCED0D4);

  /// Rouge réservé aux erreurs et aux actions destructrices.
  static const Color rouge = Color(0xFFB3261E);
}

class AppTheme {
  static const Color blanc = PaletteEsc.blanc;
  static const Color bleu = PaletteEsc.bleu;
  static const Color texte = PaletteEsc.texte;
  static const Color texteSecondaire = PaletteEsc.texteSecondaire;
  static const Color surface = PaletteEsc.surface;
  static const Color boutonSecondaire = PaletteEsc.boutonSecondaire;
  static const Color bordure = PaletteEsc.bordure;
  static const Color rougeErreur = PaletteEsc.rouge;

  // Alias historiques, valeurs de la nouvelle identité.
  static const Color violetProfond = PaletteEsc.texte;
  @Deprecated('Utiliser texte')
  static const Color bleuNuit = PaletteEsc.texte;
  static const Color violetSecondaire = PaletteEsc.texte;
  static const Color violetVif = PaletteEsc.bleu;
  static const Color or = PaletteEsc.bleu;
  static const Color orFonce = PaletteEsc.bleu;
  static const Color orAttention = PaletteEsc.bleu;
  static const Color orClair = PaletteEsc.surface;
  static const Color fondPapier = PaletteEsc.blanc;
  static const Color vertFonce = PaletteEsc.bleu;
  static const Color bleuFonce = PaletteEsc.bleu;

  static const TextStyle styleCode = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 14,
    color: PaletteEsc.texte,
  );

  static ThemeData get theme => themePourFacteur(1.0);

  /// Taille de saisie compensée, jamais moins de 16 px rendus, pour
  /// éviter le zoom Safari sur iPhone à la saisie.
  static ThemeData themePourFacteur(double facteur) {
    final tailleSaisie = facteur <= 1 ? 16 / facteur : 16.0;
    return _themeUnifie(tailleSaisie: tailleSaisie);
  }

  /// Même identité pour le fidèle. Aucune palette séparée.
  static ThemeData themeMembre(ThemeData base) =>
      _themeUnifie(tailleSaisie: base.textTheme.bodyLarge?.fontSize ?? 16);

  /// Même identité pour la mère et l'annexe.
  static ThemeData themeAdmin(ThemeData base) =>
      _themeUnifie(tailleSaisie: base.textTheme.bodyLarge?.fontSize ?? 16);

  static ThemeData _themeUnifie({required double tailleSaisie}) {
    const titres = TextStyle(
      fontFamily: 'Inter',
      fontWeight: FontWeight.bold,
      color: PaletteEsc.texte,
    );
    const corps = TextStyle(fontFamily: 'Inter', color: PaletteEsc.texte);
    final formeBouton = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: PaletteEsc.bleu,
        onPrimary: PaletteEsc.blanc,
        primaryContainer: PaletteEsc.surface,
        onPrimaryContainer: PaletteEsc.texte,
        secondary: PaletteEsc.boutonSecondaire,
        onSecondary: PaletteEsc.texte,
        secondaryContainer: PaletteEsc.surface,
        onSecondaryContainer: PaletteEsc.texte,
        tertiary: PaletteEsc.texteSecondaire,
        onTertiary: PaletteEsc.blanc,
        surface: PaletteEsc.blanc,
        onSurface: PaletteEsc.texte,
        surfaceContainerLowest: PaletteEsc.blanc,
        surfaceContainerLow: PaletteEsc.blanc,
        surfaceContainer: PaletteEsc.surface,
        surfaceContainerHigh: PaletteEsc.surface,
        surfaceContainerHighest: PaletteEsc.boutonSecondaire,
        onSurfaceVariant: PaletteEsc.texteSecondaire,
        outline: PaletteEsc.bordure,
        outlineVariant: PaletteEsc.surface,
        error: PaletteEsc.rouge,
        onError: PaletteEsc.blanc,
      ),
      scaffoldBackgroundColor: PaletteEsc.blanc,
      canvasColor: PaletteEsc.blanc,
      dividerColor: PaletteEsc.bordure,
      dividerTheme: const DividerThemeData(
        color: PaletteEsc.bordure,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: PaletteEsc.texteSecondaire),
      appBarTheme: const AppBarTheme(
        backgroundColor: PaletteEsc.blanc,
        foregroundColor: PaletteEsc.texte,
        surfaceTintColor: PaletteEsc.blanc,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        shape: Border(bottom: BorderSide(color: PaletteEsc.bordure)),
        iconTheme: IconThemeData(color: PaletteEsc.texte),
        actionsIconTheme: IconThemeData(color: PaletteEsc.texteSecondaire),
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          color: PaletteEsc.texte,
          fontSize: 19,
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardThemeData(
        color: PaletteEsc.blanc,
        surfaceTintColor: PaletteEsc.blanc,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: PaletteEsc.ligne),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: PaletteEsc.texteSecondaire,
        textColor: PaletteEsc.texte,
        minTileHeight: 56,
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 15.5,
          color: PaletteEsc.texte,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: PaletteEsc.boutonSecondaire,
        selectedColor: PaletteEsc.bleu,
        checkmarkColor: PaletteEsc.blanc,
        disabledColor: PaletteEsc.surface,
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: PaletteEsc.texte,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: PaletteEsc.blanc,
          fontWeight: FontWeight.bold,
        ),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(999)),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: PaletteEsc.bleu,
        unselectedLabelColor: PaletteEsc.texteSecondaire,
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: PaletteEsc.bleu, width: 3),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: PaletteEsc.bordure,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: PaletteEsc.blanc,
        surfaceTintColor: PaletteEsc.blanc,
        indicatorColor: Colors.transparent,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? PaletteEsc.bleu : PaletteEsc.texteSecondaire,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? PaletteEsc.bleu : PaletteEsc.texteSecondaire,
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: PaletteEsc.blanc,
        indicatorColor: Colors.transparent,
        selectedIconTheme: IconThemeData(color: PaletteEsc.bleu),
        unselectedIconTheme: IconThemeData(color: PaletteEsc.texteSecondaire),
        selectedLabelTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: PaletteEsc.bleu,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: PaletteEsc.blanc,
        surfaceTintColor: PaletteEsc.blanc,
      ),
      // Création en gris. Les coquilles n'ont aucun bouton flottant.
      // Les écrans métier gardent le leur jusqu'à leur lot, en gris.
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: PaletteEsc.boutonSecondaire,
        foregroundColor: PaletteEsc.texte,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
      ),
      textTheme: TextTheme(
        headlineSmall: titres.copyWith(fontSize: 24),
        titleLarge: titres.copyWith(fontSize: 18),
        titleMedium: titres.copyWith(fontSize: 18),
        titleSmall: titres.copyWith(fontSize: 16),
        bodyLarge: TextStyle(
          fontFamily: 'Inter',
          fontSize: tailleSaisie,
          color: PaletteEsc.texte,
        ),
        bodyMedium: corps.copyWith(fontSize: 16),
        bodySmall: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: PaletteEsc.texteSecondaire,
        ),
        labelLarge: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: PaletteEsc.texte,
        ),
        labelMedium: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: PaletteEsc.texte,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 12,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: PaletteEsc.bleu,
          foregroundColor: PaletteEsc.blanc,
          disabledBackgroundColor: PaletteEsc.boutonSecondaire,
          disabledForegroundColor: PaletteEsc.texteSecondaire,
          shape: formeBouton,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: PaletteEsc.bleu,
          foregroundColor: PaletteEsc.blanc,
          elevation: 0,
          shape: formeBouton,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: PaletteEsc.boutonSecondaire,
          foregroundColor: PaletteEsc.texte,
          side: BorderSide.none,
          shape: formeBouton,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: PaletteEsc.texteSecondaire,
          shape: formeBouton,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: PaletteEsc.texteSecondaire,
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        constraints: BoxConstraints(minHeight: 56),
        filled: true,
        fillColor: PaletteEsc.surface,
        hintStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 16,
          color: PaletteEsc.texteSecondaire,
        ),
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 16,
          color: PaletteEsc.texteSecondaire,
        ),
        prefixIconColor: PaletteEsc.texteSecondaire,
        suffixIconColor: PaletteEsc.texteSecondaire,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: PaletteEsc.bordure),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: PaletteEsc.bordure),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: PaletteEsc.bleu, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: PaletteEsc.rouge),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: PaletteEsc.rouge, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: PaletteEsc.blanc,
        surfaceTintColor: PaletteEsc.blanc,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: titres.copyWith(fontSize: 18),
        contentTextStyle: corps.copyWith(fontSize: 16),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: PaletteEsc.blanc,
        surfaceTintColor: PaletteEsc.blanc,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: PaletteEsc.bleu,
        textColor: PaletteEsc.blanc,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: PaletteEsc.bleu,
        linearTrackColor: PaletteEsc.surface,
        circularTrackColor: PaletteEsc.surface,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((_) => PaletteEsc.blanc),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? PaletteEsc.bleu
              : PaletteEsc.boutonSecondaire;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (_) => Colors.transparent,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? PaletteEsc.bleu
              : PaletteEsc.blanc;
        }),
        checkColor: WidgetStateProperty.resolveWith((_) => PaletteEsc.blanc),
        side: const BorderSide(color: PaletteEsc.bordure, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? PaletteEsc.bleu
              : PaletteEsc.texteSecondaire;
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: PaletteEsc.texte,
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          color: PaletteEsc.blanc,
        ),
        actionTextColor: PaletteEsc.blanc,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: PaletteEsc.bleu,
        selectionColor: PaletteEsc.bleu.withValues(alpha: 0.25),
        selectionHandleColor: PaletteEsc.bleu,
      ),
    );
  }
}

/// Espacements verrouillés, grille de 4 px. Les marges de coquille
/// valent 20 px, posées par les en-têtes et les listes du lot 1.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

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

/// Alias historique de l'espace membre, valeurs unifiées du lot 1.
abstract final class PaletteMembre {
  static const Color violetRoyal = PaletteEsc.texte;
  static const Color accent = PaletteEsc.bleu;
  static const Color degradeSecondaire = PaletteEsc.texte;
  static const Color or = PaletteEsc.bleu;
  static const Color orTexte = PaletteEsc.bleu;
  static const Color fond = PaletteEsc.blanc;
  static const Color bordure = PaletteEsc.bordure;
  static const Color surfaceDouce = PaletteEsc.surface;
  static const Color texte = PaletteEsc.texte;
  static const Color texteSecondaire = PaletteEsc.texteSecondaire;
  static const Color orSurViolet = PaletteEsc.blanc;
}

/// Alias historique de l'espace admin, valeurs unifiées du lot 1.
/// Le vert devient bleu, l'ambre devient gris, le rose devient rouge.
/// Aucune de ces teintes ne survit dans les thèmes.
abstract final class PaletteAdmin {
  static const Color violet = PaletteEsc.texte;
  static const Color violetSecondaire = PaletteEsc.texte;
  static const Color violetFonce = PaletteEsc.texte;
  static const Color or = PaletteEsc.bleu;
  static const Color texte = PaletteEsc.texte;
  static const Color texteAttenue = PaletteEsc.texteSecondaire;
  static const Color bordure = PaletteEsc.bordure;
  static const Color surfaceDouce = PaletteEsc.surface;
  static const Color fond = PaletteEsc.surface;
  static const Color orClair = PaletteEsc.surface;
  static const Color vert = PaletteEsc.bleu;
  static const Color fondVert = PaletteEsc.surface;
  static const Color rouge = PaletteEsc.rouge;
  static const Color fondRouge = PaletteEsc.surface;
  static const Color rose = PaletteEsc.rouge;
  static const Color fondRose = PaletteEsc.surface;
  static const Color ambre = PaletteEsc.texteSecondaire;
}
