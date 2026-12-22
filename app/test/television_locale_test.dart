import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:esystem_church/services/television_intelligente.dart';
import 'package:esystem_church/services/television_locale_io.dart';
import 'package:flutter_test/flutter_test.dart';

String _description(String fabricant, String nom) =>
    '''<?xml version="1.0"?>
<root xmlns="urn:schemas-upnp-org:device-1-0">
<URLBase>http://192.168.1.50:9197</URLBase>
<device>
<deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
<friendlyName>$nom</friendlyName>
<manufacturer>$fabricant</manufacturer>
<modelName>TV 2024</modelName><modelNumber>55</modelNumber>
<UDN>uuid:test-$fabricant</UDN>
<serviceList>
<service><serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>
<controlURL>/upnp/control/AVTransport1</controlURL></service>
<service><serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType>
<controlURL>/upnp/control/RenderingControl1</controlURL></service>
</serviceList></device></root>''';

Future<String> _lireUrl(Uri url, {String? plage}) async {
  final client = HttpClient();
  try {
    final requete = await client.getUrl(url);
    if (plage != null) requete.headers.set(HttpHeaders.rangeHeader, plage);
    final reponse = await requete.close();
    expect(reponse.statusCode, plage == null ? 200 : 206);
    return await utf8.decoder.bind(reponse).join();
  } finally {
    client.close(force: true);
  }
}

class _VraiHttpOverrides extends HttpOverrides {
  @override
  // ignore: unnecessary_overrides
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context);
}

void main() {
  setUpAll(() => HttpOverrides.global = _VraiHttpOverrides());
  test('SSDP privé seulement, Samsung LG DLNA parsés', () {
    const reponse =
        'HTTP/1.1 200 OK\r\n'
        'LOCATION: http://192.168.1.50:9197/description.xml\r\n'
        'ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n'
        'USN: uuid:test::urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n';
    expect(
      analyserReponseSsdpTelevision(reponse, '192.168.1.50')?.location,
      contains('description.xml'),
    );
    expect(analyserReponseSsdpTelevision(reponse, '8.8.8.8'), isNull);
    expect(estAdressePriveeTelevision('192.168.1.50'), isTrue);
    expect(estAdressePriveeTelevision('8.8.8.8'), isFalse);

    for (final fabricant in ['Samsung', 'LG']) {
      final description = analyserDescriptionDlnaTelevision(
        _description(fabricant, '$fabricant Salle'),
        Uri.parse('http://192.168.1.50:9197/description.xml'),
      );
      expect(description.fabricant, fabricant);
      expect(description.controleAvTransport?.path, contains('AVTransport'));
      expect(description.controleRendu?.path, contains('RenderingControl'));
    }
  });

  test('Roku TCL infos applications DIAL AirPlay modèle', () {
    final infos = analyserInfosRokuTelevision('''
<device-info><friendly-device-name>TCL Roku TV</friendly-device-name>
<user-device-name>Salon</user-device-name><vendor-name>TCL</vendor-name>
<model-name>TCL Roku TV</model-name><model-number>55S450G</model-number>
<software-version>14.1.4</software-version><serial-number>secret</serial-number>
</device-info>''');
    expect(infos['vendor-name'], 'TCL');
    expect(infos['model-number'], '55S450G');
    final applications = analyserApplicationsRokuTelevision('''
<apps><app id="782875">Media Assistant</app>
<app id="2213">Roku Media Player</app></apps>''');
    expect(applications['782875'], 'Media Assistant');
    expect(applications['2213'], 'Roku Media Player');
    expect(
      airPlayRokuProbableTelevision(modele: 'A1234', version: '14.1'),
      isTrue,
    );
    expect(
      airPlayRokuProbableTelevision(modele: '5123', version: '9.4'),
      isFalse,
    );
    expect(
      airPlayRokuProbableTelevision(modele: '55S450G', version: '14.1'),
      isNull,
    );
  });

  test('DIDL SOAP Roku échappés et paramètres', () {
    final didl = construireDidlTelevision(
      titre: 'Verset <Jean> & foi',
      mime: 'image/png',
      url: Uri.parse('http://192.168.1.10:1234/contenu/abc'),
      taille: 42,
    );
    expect(didl, contains('Verset &lt;Jean&gt; &amp; foi'));
    expect(didl, contains('object.item.imageItem.photo'));
    final soap = construireSoapTelevision(
      'urn:schemas-upnp-org:service:AVTransport:1',
      'SetAVTransportURI',
      {'CurrentURIMetaData': didl},
    );
    expect(soap, contains('&lt;DIDL-Lite'));
    final parametres = parametresRokuTelevision(
      contenu: ContenuTelevision(
        type: 'media',
        titre: 'Annonce',
        mime: 'video/mp4',
        octets: Uint8List.fromList([1]),
      ),
      url: Uri.parse('http://192.168.1.10:1234/contenu/abc'),
    );
    expect(parametres['t'], 'v');
    expect(parametres['videoFormat'], 'mp4');
  });

  test('DLNA envoi pause volume contenu tokenisé Range', () async {
    final actions = <String>[];
    String? urlContenu;
    final serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => serveur.close(force: true));
    serveur.listen((requete) async {
      final corps = await utf8.decoder.bind(requete).join();
      final action = requete.headers.value('soapaction') ?? '';
      actions.add(action);
      if (action.contains('SetAVTransportURI')) {
        urlContenu = RegExp(r'<CurrentURI>(.*?)</CurrentURI>')
            .firstMatch(corps)
            ?.group(1);
      }
      final reponse = action.contains('GetVolume')
          ? construireSoapTelevision(
              'urn:schemas-upnp-org:service:RenderingControl:1',
              'GetVolumeResponse',
              {'CurrentVolume': '35'},
            )
          : '<ok/>';
      requete.response.headers.contentType = ContentType.parse('text/xml');
      requete.response.write(reponse);
      await requete.response.close();
    });
    final base = Uri(scheme: 'http', host: '127.0.0.1', port: serveur.port);
    final service = ServiceTelevisionLocaleIo(
      appareilsTest: [
        AppareilTelevisionLocal(
          television: const TelevisionDecouverte(
            id: 'dlna:test',
            nom: 'Samsung Salle',
            protocole: 'DLNA',
            fabricant: 'Samsung',
            capacites: {
              'dlna_direct',
              'envoi_image',
              'envoi_video',
              'envoi_audio',
              'pause',
              'volume',
              'ecran_noir',
            },
          ),
          hote: '127.0.0.1',
          controleAvTransport: base.resolve('/av'),
          controleRendu: base.resolve('/rendu'),
        ),
      ],
    );
    addTearDown(service.deconnecter);
    await service.rechercher();
    final etat = await service.connecter('dlna:test');
    expect(etat.volume, 35);
    await service.envoyer(
      ContenuTelevision(
        type: 'verset',
        titre: 'Jean 1:1',
        mime: 'image/png',
        octets: Uint8List.fromList(utf8.encode('image-test')),
      ),
    );
    expect(actions.join(' '), contains('SetAVTransportURI'));
    expect(actions.join(' '), contains('#Play'));
    expect(urlContenu, isNotNull);
    expect(await _lireUrl(Uri.parse(urlContenu!)), 'image-test');
    expect(await _lireUrl(Uri.parse(urlContenu!), plage: 'bytes=0-4'), 'image');
    await service.pauseLecture(true);
    await service.volume(55);
    expect(actions.join(' '), contains('#Pause'));
    expect(actions.join(' '), contains('#SetVolume'));
  });

  test('Roku Media Assistant vidéo pause, image Media Player', () async {
    final chemins = <String>[];
    final serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, 8060);
    addTearDown(() => serveur.close(force: true));
    serveur.listen((requete) async {
      chemins.add('${requete.method} ${requete.uri}');
      await requete.drain<void>();
      if (requete.uri.path == '/query/device-info') {
        requete.response.write(
          '<device-info><vendor-name>TCL</vendor-name>'
          '<model-number>55S450G</model-number>'
          '<software-version>14.1</software-version></device-info>',
        );
      } else {
        requete.response.statusCode = 204;
      }
      await requete.response.close();
    });
    final service = ServiceTelevisionLocaleIo(
      appareilsTest: [
        const AppareilTelevisionLocal(
          television: TelevisionDecouverte(
            id: 'roku:test',
            nom: 'TCL Roku TV',
            protocole: 'TCL Roku',
            fabricant: 'TCL',
            capacites: {
              'dial',
              'dlna_lecture',
              'envoi_video',
              'envoi_audio',
              'pause',
            },
          ),
          hote: '127.0.0.1',
          roku: true,
          mediaAssistant: true,
          lecteurDlnaRoku: true,
          versionRoku: '14.1',
        ),
      ],
    );
    addTearDown(service.deconnecter);
    await service.rechercher();
    await service.connecter('roku:test');
    await service.envoyer(
      ContenuTelevision(
        type: 'media',
        titre: 'Annonce',
        mime: 'video/mp4',
        octets: Uint8List.fromList([0, 1, 2, 3]),
      ),
    );
    expect(chemins.join('\n'), contains('/launch/782875'));
    expect(chemins.join('\n'), contains('t=v'));
    expect(chemins.join('\n'), contains('videoFormat=mp4'));
    await service.pauseLecture(true);
    expect(chemins.join('\n'), contains('/keypress/Play'));
    await expectLater(
      service.envoyer(
        ContenuTelevision(
          type: 'verset',
          titre: 'Jean 1:1',
          mime: 'image/png',
          octets: Uint8List.fromList([1, 2, 3]),
        ),
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('Roku Media Player'),
        ),
      ),
    );
    await expectLater(service.volume(50), throwsStateError);
  });

  test('appairage LG demande PIN puis confirmation code', () {
    final demande = demandeAppairageLgTelevision();
    expect(demande['type'], 'register');
    expect((demande['payload'] as Map)['pairingType'], 'PIN');
    final confirmation = confirmationCodeLgTelevision('12345678');
    expect(confirmation['uri'], 'ssap://pairing/setPin');
    expect((confirmation['payload'] as Map)['pin'], '12345678');
    expect(
      estTelevisionLgTelevision(
        const TelevisionDecouverte(
          id: 'dlna:lg',
          nom: 'TV Salon',
          fabricant: 'LG Electronics',
          modele: 'webOS TV',
        ),
      ),
      isTrue,
    );
    expect(
      estTelevisionLgTelevision(
        const TelevisionDecouverte(
          id: 'roku:tcl',
          nom: 'TCL Roku TV',
          fabricant: 'TCL',
        ),
      ),
      isFalse,
    );
  });
}
