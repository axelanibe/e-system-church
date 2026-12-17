import 'dart:async';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/lecture_audio_bible.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _ApiAudio extends FauxApiService {
  @override
  Future<List<VersionBible>> getVersionsBible() async => const [
    VersionBible(
      id: 'lsg1910',
      nom: 'Louis Segond 1910',
      langue: 'fr',
      livres: 1,
      versets: 2,
    ),
  ];

  @override
  Future<List<LivreBible>> getLivresBible({
    String version = 'lsg1910',
  }) async => const [
    LivreBible(code: 'GEN', nom: 'Genèse', testament: 'ancien', chapitres: 1),
  ];

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async => const ChapitreBible(
    livre: 'Genèse',
    code: 'GEN',
    chapitre: 1,
    chapitres: 1,
    versets: [
      VersetBible(numero: 1, texte: 'Texte Exemple du premier verset.'),
      VersetBible(numero: 2, texte: 'Texte Exemple du second verset.'),
    ],
  );
}

class _EtatAudio extends AppState {
  _EtatAudio(this._api);
  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-exemple',
    code: 'ESC-0001',
    name: 'Église Exemple',
    city: 'Ville Exemple',
    commune: 'Commune Exemple',
    country: 'Pays Exemple',
    phone: '',
    email: '',
    status: 'active',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'fidele-exemple',
    email: 'fidele@example.ci',
    fullName: 'Fidèle Exemple',
  );

  @override
  bool get isMembre => true;
}

/// Faux lecteur chapitre et voix. Chaque geste est journalisé,
/// le test prouve pause immédiate et reprise exacte.
class _LecteurFaux implements LecteurChapitreAudioBible {
  _LecteurFaux({this.demarreChapitre = true, this.chargement});

  final bool demarreChapitre;
  final Completer<bool>? chargement;
  final List<String> gestes = [];
  void Function(int verset)? onVerset;
  void Function()? onFinChapitre;
  void Function()? onFinVoix;
  bool pauseChapitreDemandee = false;

  @override
  Future<bool> lireChapitre({
    required String codeLivre,
    required int chapitre,
    required String version,
    required int depuisVerset,
    required int totalVersets,
    required double vitesse,
    required void Function(int verset) onVerset,
    required void Function() onFin,
  }) async {
    gestes.add('chapitre $codeLivre $chapitre $version $depuisVerset');
    this.onVerset = onVerset;
    onFinChapitre = onFin;
    final resultat =
        chargement != null ? await chargement!.future : demarreChapitre;
    if (resultat) onVerset(depuisVerset);
    return resultat;
  }

  @override
  Future<void> pauseChapitre() async {
    pauseChapitreDemandee = true;
    gestes.add('pause chapitre');
  }

  @override
  Future<void> reprendreChapitre() async {
    pauseChapitreDemandee = false;
    gestes.add('reprendre chapitre');
  }

  @override
  Future<void> definirVitesseChapitre(double vitesse) async {
    gestes.add('vitesse $vitesse');
  }

  @override
  Future<void> parler(
    String texte, {
    required String langue,
    required void Function() onFin,
    double vitesse = 1,
  }) async {
    gestes.add('voix $langue $texte');
    onFinVoix = onFin;
  }

  @override
  Future<bool> pauseVoix() async {
    gestes.add('pause voix');
    return true;
  }

  @override
  Future<void> reprendreVoix() async {
    gestes.add('reprendre voix');
  }

  @override
  Future<void> arreter() async {
    gestes.add('arrêter');
  }
}

Future<void> _monter(WidgetTester tester, _LecteurFaux lecteur) async {
  final api = _ApiAudio();
  await tester.runAsync(
    () =>
        api.login(identifiant: DemoAccounts.membreEmail, password: 'demo1234'),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatAudio(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: BibleFideleScreen(lecteurAudio: lecteur),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _toucherAudio(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('bouton-audio-bible')));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('WordProject adresses', () {
    test('français, anglais, dernier livre, inconnu', () {
      expect(
        urlAudioWordProject(codeLivre: 'GEN', chapitre: 1, version: 'lsg1910'),
        'https://www.wordproaudio.net/bibles/app/audio/7/1/1.mp3',
      );
      expect(
        urlAudioWordProject(codeLivre: 'GEN', chapitre: 1, version: 'kjv'),
        'https://www.wordproaudio.net/bibles/app/audio/1/1/1.mp3',
      );
      expect(
        urlAudioWordProject(codeLivre: 'REV', chapitre: 22, version: 'lsg1910'),
        'https://www.wordproaudio.net/bibles/app/audio/7/66/22.mp3',
      );
      expect(
        urlAudioWordProject(codeLivre: 'XXX', chapitre: 1, version: 'lsg1910'),
        isNull,
      );
    });

    test('verset estimé borné', () {
      expect(
        versetEstimeAudio(Duration.zero, const Duration(minutes: 2), 10),
        1,
      );
      expect(
        versetEstimeAudio(
          const Duration(minutes: 1),
          const Duration(minutes: 2),
          10,
        ),
        6,
      );
      expect(
        versetEstimeAudio(
          const Duration(minutes: 3),
          const Duration(minutes: 2),
          10,
        ),
        10,
      );
      expect(versetEstimeAudio(const Duration(minutes: 1), null, 10), 1);
    });
  });

  group('Parcours pause reprise', () {
    testWidgets('WordProject pause milieu verset, reprise même point', (
      tester,
    ) async {
      final lecteur = _LecteurFaux();
      await _monter(tester, lecteur);
      await _toucherAudio(tester);
      expect(find.text('Pause'), findsOneWidget);
      expect(lecteur.gestes, ['chapitre GEN 1 lsg1910 1']);

      lecteur.onVerset?.call(2);
      await tester.pump();
      await _toucherAudio(tester);
      expect(find.text('Reprendre'), findsOneWidget);
      expect(lecteur.gestes.last, 'pause chapitre');

      await _toucherAudio(tester);
      expect(find.text('Pause'), findsOneWidget);
      expect(lecteur.gestes.last, 'reprendre chapitre');

      lecteur.onVerset?.call(2);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });

    testWidgets('pause pendant chargement, aucun démarrage sonore', (
      tester,
    ) async {
      final chargement = Completer<bool>();
      final lecteur = _LecteurFaux(chargement: chargement);
      await _monter(tester, lecteur);
      await _toucherAudio(tester);
      await _toucherAudio(tester);
      expect(find.text('Reprendre'), findsOneWidget);
      expect(lecteur.gestes, contains('pause chapitre'));

      chargement.complete(true);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Reprendre'), findsOneWidget);
      expect(lecteur.pauseChapitreDemandee, isTrue);

      await _toucherAudio(tester);
      expect(find.text('Pause'), findsOneWidget);
      expect(lecteur.gestes.last, 'reprendre chapitre');
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });

    testWidgets('repli voix pause exacte, reprise voix', (tester) async {
      final lecteur = _LecteurFaux(demarreChapitre: false);
      await _monter(tester, lecteur);
      await _toucherAudio(tester);
      expect(find.text('Pause'), findsOneWidget);
      expect(lecteur.gestes.last, contains('voix fr-FR'));

      await _toucherAudio(tester);
      expect(find.text('Reprendre'), findsOneWidget);
      expect(lecteur.gestes.last, 'pause voix');

      await _toucherAudio(tester);
      expect(find.text('Pause'), findsOneWidget);
      expect(lecteur.gestes.last, 'reprendre voix');

      lecteur.onFinVoix?.call();
      await tester.pump(const Duration(milliseconds: 300));
      expect(lecteur.gestes.last, contains('second verset'));
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });
  });
}
