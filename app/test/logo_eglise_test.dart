import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/church_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:esystem_church/utils/logo_eglise.dart';
import 'package:esystem_church/widgets/carte_membre_visuelle.dart';
import 'package:esystem_church/widgets/flux_logo.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Logo d'église (tranche logo église) : l'en-tête de Mon église affiche
/// déjà le logo via ChurchAvatar (NetworkImage quand logoUrl est renseigné,
/// initiales sinon, repli sur erreur de chargement). Ces tests figent ce
/// comportement : avec logo, l'avatar porte l'image réseau ; sans logo,
/// il porte les initiales ; l'URL relative est résolue sur l'API.
/// Sigle sans accent (correction web27, point I) : « Ministère
/// Évangélique Charismatique » donne « MEC », pas « MÉ ».

Church _eglise({String? logoUrl}) => Church.fromJson({
  'id': 'eglise-1',
  'code': 'ESC-AAAAAA',
  'name': 'Ministère Évangélique Charismatique',
  'parent_church_id': null,
  'city': 'Abidjan',
  'status': 'active',
  'logo_url': logoUrl,
});

Widget _arbre(Widget enfant) => ChangeNotifierProvider<AppState>.value(
  value: AppState(),
  child: MaterialApp(home: Scaffold(body: Center(child: enfant))),
);

Uint8List _pngBleu() {
  final image = img.Image(width: 64, height: 64);
  img.fill(image, color: img.ColorRgb8(24, 119, 242));
  return Uint8List.fromList(img.encodePng(image));
}

class _Entetes extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _Reponse extends Fake implements HttpClientResponse {
  _Reponse(this.octets);
  final Uint8List octets;
  @override
  int get statusCode => HttpStatus.ok;
  @override
  int get contentLength => octets.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  HttpHeaders get headers => _Entetes();
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(octets).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}

class _Requete extends Fake implements HttpClientRequest {
  _Requete(this.octets);
  final Uint8List octets;
  @override
  HttpHeaders get headers => _Entetes();
  @override
  Future<HttpClientResponse> close() async => _Reponse(octets);
}

class _Client extends Fake implements HttpClient {
  _Client(this.octets);
  final Uint8List octets;
  final List<Uri> urls = [];
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    urls.add(url);
    return _Requete(octets);
  }
}

void main() {
  test('Church.fromJson lit logo_url', () {
    expect(_eglise(logoUrl: '/logos/abc.png').logoUrl, '/logos/abc.png');
    expect(_eglise().logoUrl, isNull);
  });

  testWidgets('ChurchAvatar sans logo : initiales affichées', (tester) async {
    await tester.pumpWidget(_arbre(ChurchAvatar(church: _eglise())));
    expect(find.text('MEC'), findsOneWidget);
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundImage, isNull);
  });

  testWidgets('ChurchAvatar avec logo : NetworkImage avec la bonne URL', (
    tester,
  ) async {
    // Le chargement réseau échoue en test (pas de réseau) : on ignore
    // l'erreur d'image, l'assertion porte sur l'image demandée.
    final ancienneOnError = FlutterError.onError;
    FlutterError.onError = (_) {};
    addTearDown(() => FlutterError.onError = ancienneOnError);
    await tester.pumpWidget(
      _arbre(ChurchAvatar(church: _eglise(logoUrl: '/logos/abc.png'))),
    );
    await tester.pump();
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    final image = avatar.foregroundImage;
    expect(image, isA<NetworkImage>());
    expect((image as NetworkImage).url, endsWith('/logos/abc.png'));
  });

  testWidgets('ChurchAvatar avec logo externe : URL inchangée', (tester) async {
    final ancienneOnError = FlutterError.onError;
    FlutterError.onError = (_) {};
    addTearDown(() => FlutterError.onError = ancienneOnError);
    await tester.pumpWidget(
      _arbre(
        ChurchAvatar(church: _eglise(logoUrl: 'https://exemple.ci/logo.png')),
      ),
    );
    await tester.pump();
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(
      (avatar.foregroundImage as NetworkImage).url,
      'https://exemple.ci/logo.png',
    );
  });

  testWidgets('ChurchAvatar avec logo : initiales en repli seulement', (
    tester,
  ) async {
    // L'image ne charge pas en test : les initiales restent
    // visibles en repli, sans jamais se peindre sur le logo.
    final ancienneOnError = FlutterError.onError;
    FlutterError.onError = (_) {};
    addTearDown(() => FlutterError.onError = ancienneOnError);
    await tester.pumpWidget(
      _arbre(ChurchAvatar(church: _eglise(logoUrl: '/logos/abc.png'))),
    );
    await tester.pump();
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.foregroundImage, isA<NetworkImage>());
    expect(avatar.backgroundImage, isNull);
    expect(find.text('MEC'), findsOneWidget);
  });

  test('URL logo relative résolue vers API, externe gardée', () {
    expect(
      resoudreUrlLogoEglise(
        '/logos/fictif.png',
        baseUrl: 'https://api.exemple.test/',
      ),
      'https://api.exemple.test/logos/fictif.png',
    );
    expect(
      resoudreUrlLogoEglise('https://cdn.exemple.test/logo.png'),
      'https://cdn.exemple.test/logo.png',
    );
    expect(resoudreUrlLogoEglise('logo.png'), isNull);
    expect(resoudreUrlLogoEglise('  '), isNull);
  });

  test('formats téléphone compressés, HEIC rejeté proprement', () {
    final image = img.Image(width: 800, height: 400);
    img.fill(image, color: img.ColorRgb8(24, 119, 242));
    expect(compresserLogo(Uint8List.fromList(img.encodePng(image))), isNotNull);
    expect(compresserLogo(Uint8List.fromList(img.encodeJpg(image))), isNotNull);
    expect(compresserLogo(Uint8List.fromList('heic fictif'.codeUnits)), isNull);
  });

  test('logo fictif appliqué état, appartenances et faux API', () async {
    final api = FauxApiService();
    final auth = await api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    );
    final state = AppState.pourTests(
      api: api,
      user: auth.user,
      church: auth.church,
      role: 'admin_eglise',
      eglises: auth.eglises,
    );
    var notifications = 0;
    state.addListener(() => notifications++);
    final url = await state.changerLogoEglise(
      auth.church.id,
      base64Encode(_pngBleu()),
    );
    expect(url, startsWith('/logos/'));
    expect(state.church?.logoUrl, url);
    expect(
      state.eglises
          .firstWhere((e) => e.church.id == auth.church.id)
          .church
          .logoUrl,
      url,
    );
    expect(notifications, greaterThan(0));
    expect((await api.getParametres()).logoUrl, url);
  });

  testWidgets('capture logo en-tête Menu profil carte fidèle', (tester) async {
    final client = _Client(_pngBleu());
    debugNetworkImageHttpClientProvider = () => client;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const logo = '/logos/logo-fictif.png';
    const eglise = Church(
      id: 'eglise-fictive',
      code: 'ESC-0000',
      name: 'Église Fictive',
      nomTemple: 'Temple Fictif',
      city: 'Trois-Rivières',
      commune: 'Trois-Rivières',
      status: 'active',
      role: 'admin_eglise',
      logoUrl: logo,
      paysIso: 'CA',
      devise: 'CAD',
    );
    final state = AppState.pourTests(
      api: FauxApiService(),
      user: const AppUser(
        id: 'utilisateur-fictif',
        fullName: 'Personne Fictive',
        email: 'fictif@exemple.test',
      ),
      church: eglise,
      role: 'admin_eglise',
      eglises: const [Membership(church: eglise, role: 'admin_eglise')],
    );
    const membre = Member(
      id: 'membre-fictif',
      matricule: 'ESC-0000',
      fullName: 'Personne Fictive',
      status: 'actif',
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: state),
          ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales(),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: const Color(0xFFF0F2F5),
            body: ListView(
              children: [
                MaquetteEntete(
                  nom: 'Temple Fictif',
                  sousTitre: 'Trois-Rivières',
                  actions: const [],
                  onRecherche: () {},
                  afficherRecherche: false,
                  logoUrl: logo,
                  logoBaseUrl: state.apiBaseUrl,
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 18, 16, 8),
                  child: Text(
                    'Menu et profil',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      MaquetteLogoEglise(
                        logoUrl: logo,
                        baseUrl: state.apiBaseUrl,
                        taille: 52,
                      ),
                      const SizedBox(width: 16),
                      const ChurchAvatar(church: eglise, radius: 26),
                      const SizedBox(width: 16),
                      const LogoEgliseEntete(church: eglise, taille: 52),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 22, 16, 8),
                  child: Text(
                    'Carte fidèle',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: CarteMembreVisuelle(
                    member: membre,
                    qrData: 'logo-fictif',
                    fidele: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(client.urls, isNotEmpty);
    expect(
      client.urls.every(
        (url) => url.toString().endsWith('/logos/logo-fictif.png'),
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
    // Invariant flutter_test : remettre la variable debug avant la fin
    // du test, addTearDown arrive trop tard. Image déjà décodée en cache.
    debugNetworkImageHttpClientProvider = null;
    // Golden binaire non poussable par le connecteur GitHub texte.
    // Comparaison active dès le PNG présent dans le dépôt, assertions
    // structurelles ci-dessus toujours actives en CI sans le fichier.
    if (File('test/goldens/logo_eglise_surfaces_390.png').existsSync()) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/logo_eglise_surfaces_390.png'),
      );
    }
  });
}
