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
  seq: 0,
  chargerSdk: function (cfg) {
    var cle = cfg.clientId + '|' + (cfg.userIdToken || '') + '|' + cfg.hote;
    if (window.paypal && window.__escPaypalSdkCle === cle) {
      return Promise.resolve();
    }
    if (window.paypal && window.__escPaypalSdkCle !== cle) {
      return Promise.reject(new Error('SDK PayPal déjà chargé.'));
    }
    return new Promise(function (resolve, reject) {
      var script = document.createElement('script');
      var params = new URLSearchParams({
        'client-id': cfg.clientId,
        components: 'card-fields',
        currency: 'CAD',
        intent: 'capture'
      });
      script.src = 'https://' + cfg.hote + '/sdk/js?' + params.toString();
      if (cfg.userIdToken) {
        script.setAttribute('data-user-id-token', cfg.userIdToken);
      }
      script.onload = function () {
        window.__escPaypalSdkCle = cle;
        resolve();
      };
      script.onerror = function () {
        reject(new Error('SDK PayPal impossible à charger.'));
      };
      document.head.appendChild(script);
    });
  },
  init: async function (cfg, creer, approuve, erreur) {
    await this.chargerSdk(cfg);
    if (!window.paypal || !window.paypal.CardFields) {
      throw new Error('Champs carte PayPal indisponibles.');
    }
    var options = {
      style: {
        input: {
          'font-size': '16px',
          'font-family': 'Inter, sans-serif',
          color: '#050505'
        },
        '.invalid': { color: '#B3261E' }
      },
      onError: function (err) {
        erreur(String((err && err.message) || err || 'Paiement refusé.'));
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
    var champs = window.paypal.CardFields(options);
    if (!champs.isEligible()) {
      throw new Error('Champs carte PayPal non éligibles.');
    }
    var numero = document.getElementById(cfg.numberId);
    var expiration = document.getElementById(cfg.expiryId);
    var cvc = document.getElementById(cfg.cvvId);
    if (!numero || !expiration || !cvc) {
      throw new Error('Cadres carte absents.');
    }
    await champs.NumberField({ placeholder: '1234 1234 1234 1234' })
      .render(numero);
    await champs.ExpiryField({ placeholder: 'MM/AA' }).render(expiration);
    await champs.CVVField({ placeholder: 'CVC' }).render(cvc);
    var id = 'esc-paypal-' + (++this.seq);
    this.instances[id] = champs;
    return id;
  },
  submit: async function (id) {
    var champs = this.instances[id];
    if (!champs) throw new Error('Champs carte PayPal absents.');
    await champs.submit();
  },
  dispose: function (id) {
    delete this.instances[id];
  }
};
''';

/// Contrôleur web des champs hébergés PayPal CardFields.
class PaypalCardFieldsController {
  PaypalCardFieldsController() {
    _numero = ++_compteur;
    for (final type in const ['number', 'expiry', 'cvv']) {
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
      'width:100%;height:100%;display:flex;align-items:center;'.toJS,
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
      throw StateError('Champs carte PayPal non prêts.');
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
    return HtmlElementView(
      key: ValueKey<String>(_viewType(type)),
      viewType: _viewType(type),
    );
  }
}
