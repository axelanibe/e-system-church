import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

@JS('eval')
external JSAny? _eval(JSString code);

/// Pont JS minimal vers le SDK PayPal. Les champs sont des
/// iframes PayPal, numéro et CVC ne traversent jamais Flutter.
/// createOrder ou createVaultSetupToken, jamais les deux.
const String _pontJs = r'''
window.__escPaypalCardFields = window.__escPaypalCardFields || {
  instances: {},
  sdkParCle: {},
  seq: 0,
  sdkSeq: 0,
  installerStyles: function () {
    if (document.getElementById('esc-paypal-field-styles')) return;
    var style = document.createElement('style');
    style.id = 'esc-paypal-field-styles';
    style.textContent =
      '.esc-paypal-field{box-sizing:border-box!important;width:100%!important;' +
      'height:52px!important;min-height:52px!important;max-height:52px!important;' +
      'overflow:hidden!important;position:relative!important;display:block!important;' +
      'margin:0!important;padding:0!important;border:0!important;background:transparent!important}' +
      '.esc-paypal-field iframe{box-sizing:border-box!important;width:100%!important;' +
      'height:52px!important;min-height:52px!important;max-height:52px!important;' +
      'display:block!important;margin:0!important;padding:0!important;border:0!important;' +
      'outline:0!important;box-shadow:none!important;background:transparent!important}';
    document.head.appendChild(style);
  },
  chargerSdk: function (cfg) {
    this.installerStyles();
    var cle = cfg.clientId + '|' + (cfg.userIdToken || '') + '|' + cfg.hote;
    if (this.sdkParCle[cle]) return this.sdkParCle[cle];
    var self = this;
    var namespace = 'escPaypalSdk' + (++this.sdkSeq);
    var promesse = new Promise(function (resolve, reject) {
      var script = document.createElement('script');
      var params = new URLSearchParams({
        'client-id': cfg.clientId,
        components: 'card-fields',
        currency: 'CAD',
        intent: 'capture'
      });
      script.src = 'https://' + cfg.hote + '/sdk/js?' + params.toString();
      script.setAttribute('data-namespace', namespace);
      if (cfg.userIdToken) {
        script.setAttribute('data-user-id-token', cfg.userIdToken);
      }
      script.onload = function () {
        var sdk = window[namespace];
        if (!sdk || !sdk.CardFields) {
          delete self.sdkParCle[cle];
          reject(new Error('Nouvelle carte indisponible pour le moment.'));
          return;
        }
        resolve(sdk);
      };
      script.onerror = function () {
        delete self.sdkParCle[cle];
        reject(new Error('Nouvelle carte indisponible pour le moment.'));
      };
      document.head.appendChild(script);
    });
    this.sdkParCle[cle] = promesse;
    return promesse;
  },
  preparerCadre: function (element) {
    element.innerHTML = '';
    element.style.cssText =
      'box-sizing:border-box;width:100%;height:52px;min-height:52px;' +
      'max-height:52px;overflow:hidden;position:relative;display:block;' +
      'margin:0;padding:0;border:0;background:transparent;';
  },
  contraindreIframe: function (element) {
    var iframe = element.querySelector('iframe');
    if (!iframe) return;
    iframe.style.cssText =
      'box-sizing:border-box;width:100%;height:52px;min-height:52px;' +
      'max-height:52px;display:block;margin:0;padding:0;border:0;' +
      'outline:0;box-shadow:none;background:transparent;';
    iframe.setAttribute('scrolling', 'no');
  },
  init: async function (cfg, creer, approuve, erreur) {
    var sdk = await this.chargerSdk(cfg);
    var options = {
      style: {
        input: {
          'font-size': '16px',
          'font-family': 'Inter, sans-serif',
          'line-height': '52px',
          height: '52px',
          padding: '0 12px',
          margin: '0',
          border: 'none',
          'border-radius': '0',
          background: 'transparent',
          'box-shadow': 'none',
          outline: 'none',
          appearance: 'none',
          '-webkit-appearance': 'none',
          color: '#050505'
        },
        ':focus': {
          border: 'none',
          'box-shadow': 'none',
          outline: 'none'
        },
        '.invalid': { color: '#B3261E' }
      },
      onError: function () {
        erreur(cfg.vaultSeulement
          ? 'Carte non enregistrée. Vérifiez la carte et réessayez.'
          : 'Paiement refusé. Vérifiez la carte et réessayez.');
      }
    };
    if (cfg.vaultSeulement) {
      options.createVaultSetupToken = async function () {
        return await creer();
      };
      options.onApprove = async function (data) {
        await approuve(data.vaultSetupToken, true);
      };
    } else {
      options.createOrder = async function () {
        return await creer();
      };
      options.onApprove = async function (data) {
        await approuve(data.orderID, false);
      };
    }
    var champs = sdk.CardFields(options);
    if (!champs.isEligible()) {
      throw new Error('Nouvelle carte indisponible pour le moment.');
    }
    var nom = document.getElementById(cfg.nameId);
    var numero = document.getElementById(cfg.numberId);
    var expiration = document.getElementById(cfg.expiryId);
    var cvc = document.getElementById(cfg.cvvId);
    if (!nom || !numero || !expiration || !cvc) {
      throw new Error('Nouvelle carte indisponible pour le moment.');
    }
    this.preparerCadre(nom);
    this.preparerCadre(numero);
    this.preparerCadre(expiration);
    this.preparerCadre(cvc);
    await champs.NameField({ placeholder: 'Nom sur la carte' }).render(nom);
    this.contraindreIframe(nom);
    await champs.NumberField({ placeholder: '1234 1234 1234 1234' })
      .render(numero);
    this.contraindreIframe(numero);
    await champs.ExpiryField({ placeholder: 'MM/AA' }).render(expiration);
    this.contraindreIframe(expiration);
    await champs.CVVField({ placeholder: 'CVC' }).render(cvc);
    this.contraindreIframe(cvc);
    var id = 'esc-paypal-' + (++this.seq);
    this.instances[id] = champs;
    return id;
  },
  submit: async function (id) {
    var champs = this.instances[id];
    if (!champs) {
      throw new Error('Nouvelle carte indisponible pour le moment.');
    }
    var etat = await champs.getState();
    var nom = etat && etat.fields ? etat.fields.cardNameField : null;
    if (!nom || nom.isEmpty || !nom.isValid) {
      throw new Error('Nom sur la carte requis.');
    }
    await champs.submit();
  },
  dispose: function (id) {
    var champs = this.instances[id];
    delete this.instances[id];
    try {
      if (champs && champs.close) champs.close();
    } catch (_) {}
  }
};
''';

/// Contrôleur web des champs hébergés PayPal CardFields.
class PaypalCardFieldsController {
  PaypalCardFieldsController() {
    _numero = ++_compteur;
    for (final type in const ['name', 'number', 'expiry', 'cvv']) {
      ui_web.platformViewRegistry.registerViewFactory(
        _viewType(type),
        (int viewId) => _creerDiv(type),
      );
    }
  }

  static int _compteur = 0;
  late final int _numero;
  String? _instanceId;

  bool get disponible => true;
  bool get pret => _instanceId != null;

  String _viewType(String type) => 'esc-paypal-$_numero-$type';
  String _elementId(String type) => 'esc-paypal-$_numero-$type';

  Object _creerDiv(String type) {
    final document = globalContext.getProperty<JSObject>('document'.toJS);
    final div = document.callMethod<JSObject>('createElement'.toJS, 'div'.toJS);
    div.setProperty('id'.toJS, _elementId(type).toJS);
    div.setProperty('className'.toJS, 'esc-paypal-field'.toJS);
    final style = div.getProperty<JSObject>('style'.toJS);
    style.setProperty(
      'cssText'.toJS,
      'box-sizing:border-box;width:100%;height:52px;min-height:52px;max-height:52px;overflow:hidden;position:relative;display:block;margin:0;padding:0;border:0;background:transparent;'
          .toJS,
    );
    return div;
  }

  JSObject get _pont {
    var pont = globalContext.getProperty<JSAny?>('__escPaypalCardFields'.toJS);
    if (pont == null) {
      _eval(_pontJs.toJS);
      pont = globalContext.getProperty<JSAny?>('__escPaypalCardFields'.toJS);
    }
    return pont! as JSObject;
  }

  Future<void> preparer({
    required String clientId,
    String? environnement,
    String? userIdToken,
    required bool vaultSeulement,
    required Future<String> Function() creer,
    required Future<void> Function(String id, bool vault) approuve,
    required void Function(Object erreur) erreur,
  }) async {
    if (_instanceId != null) return;
    final sandbox =
        (environnement ?? '').toLowerCase().contains('sandbox') ||
        (environnement ?? '').toLowerCase().contains('test');
    final config = <String, Object?>{
      'clientId': clientId,
      'userIdToken': userIdToken,
      'vaultSeulement': vaultSeulement,
      'hote': sandbox ? 'www.sandbox.paypal.com' : 'www.paypal.com',
      'nameId': _elementId('name'),
      'numberId': _elementId('number'),
      'expiryId': _elementId('expiry'),
      'cvvId': _elementId('cvv'),
    };
    final creerJs = (() => creer().then((valeur) => valeur.toJS).toJS).toJS;
    final approuveJs =
        ((JSString id, JSBoolean vault) =>
                approuve(
                  id.toDart,
                  vault.toDart,
                ).then<JSAny?>((_) => null).toJS)
            .toJS;
    final erreurJs = ((JSString message) => erreur(message.toDart)).toJS;
    final promesse = _pont.callMethod<JSPromise<JSString>>(
      'init'.toJS,
      config.jsify(),
      creerJs,
      approuveJs,
      erreurJs,
    );
    _instanceId = (await promesse.toDart).toDart;
  }

  Future<void> soumettre() async {
    final id = _instanceId;
    if (id == null) {
      throw StateError('Nouvelle carte indisponible pour le moment.');
    }
    final promesse = _pont.callMethod<JSPromise<JSAny?>>(
      'submit'.toJS,
      id.toJS,
    );
    await promesse.toDart;
  }

  void dispose() {
    final id = _instanceId;
    _instanceId = null;
    if (id != null) {
      try {
        _pont.callMethod<JSAny?>('dispose'.toJS, id.toJS);
      } catch (_) {
        // Feuille fermée, iframes retirées avec le DOM.
      }
    }
  }

  Widget champ(String type) {
    return SizedBox.expand(
      child: ClipRect(
        child: HtmlElementView(
          key: ValueKey<String>(_viewType(type)),
          viewType: _viewType(type),
        ),
      ),
    );
  }
}
