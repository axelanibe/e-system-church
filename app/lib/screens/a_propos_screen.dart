import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// À propos, même écran pour la mère, la tutelle, le fidèle et la
/// Plateforme, depuis les paramètres communs de chaque accès.
/// Logo sur fond blanc pur. Texte fourni par Axel le 16 décembre
/// 2026, corrections approuvées le même jour intégrées, milliers
/// d'églises en ambition, transfert après acceptation de l'église
/// destination, logiciel ordinateur administratif, même compte et
/// mêmes données. Aucun texte inventé, aucun placeholder.
class AProposScreen extends StatelessWidget {
  const AProposScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('À propos')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _EnteteBlanche(),
                SizedBox(height: 14),
                _CarteTexte(
                  paragraphes: [
                    'E-SYSTEM CHURCH est une plateforme numérique internationale conçue pour accompagner les églises du monde entier dans leur gestion administrative, organisationnelle et financière.',
                    'Notre vision est de mettre à la disposition de toutes les communautés chrétiennes, quelle que soit leur taille ou leur localisation géographique, un environnement numérique unique, moderne et accessible.',
                  ],
                ),
                SizedBox(height: 14),
                _CarteTexte(
                  titre: 'Une seule plateforme pour toutes les églises',
                  paragraphes: [
                    'E-SYSTEM CHURCH permet à plusieurs églises, situées dans différents pays, de travailler simultanément au sein d’un même écosystème numérique, tout en conservant leur identité, leur autonomie et leur organisation.',
                    'Chaque église dispose de son propre espace sécurisé. Ses membres, ses responsables, ses activités et ses informations restent strictement séparés de ceux des autres églises. Chaque fidèle est ainsi rattaché à une seule église d’appartenance. Le transfert du fidèle est possible après acceptation de l’église destination.',
                  ],
                ),
                SizedBox(height: 14),
                _CarteTexte(
                  titre: 'Une gestion complète et centralisée',
                  paragraphes: [
                    'Grâce à une seule application, chaque église peut gérer efficacement :',
                  ],
                  puces: [
                    'Les membres : inscriptions, profils, dossiers et cartes de membre.',
                    'Les cultes et activités : planification, calendrier et suivi des célébrations.',
                    'Les finances : recettes, dépenses, contributions et rapports financiers.',
                    'Les campagnes : organisation, suivi et gestion des campagnes et projets.',
                    'Les attestations et documents : création et délivrance de documents officiels.',
                    'Les départements et responsables : organisation des services et coordination des équipes.',
                  ],
                ),
                SizedBox(height: 14),
                _CarteTexte(
                  titre: 'Accessible partout, sur tous les appareils',
                  paragraphes: [
                    'Disponible sur le Web et sur les appareils mobiles, E-SYSTEM CHURCH offre une expérience unifiée. Les données sont synchronisées afin que les utilisateurs autorisés puissent retrouver les mêmes informations, qu’ils se connectent depuis un ordinateur, une tablette ou un téléphone.',
                    'Le logiciel ordinateur administratif utilise le même compte et les mêmes données.',
                  ],
                ),
                SizedBox(height: 14),
                _CarteTexte(
                  titre: 'Notre vision',
                  paragraphes: [
                    'Nous croyons que la technologie peut contribuer à une meilleure organisation des communautés chrétiennes, faciliter leur administration et renforcer leur capacité à accomplir leur mission.',
                    'Notre ambition est de construire un écosystème numérique international au service des églises, sans frontières géographiques et sans compromettre leur identité ni leur indépendance.',
                  ],
                ),
                SizedBox(height: 14),
                _CarteFinale(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo pro intact, fond blanc pur, titre et slogan fournis.
class _EnteteBlanche extends StatelessWidget {
  const _EnteteBlanche();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('a-propos-entete-blanche'),
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        children: [
          Image(
            image: AssetImage('assets/logo-e-system-pro.png'),
            width: 120,
            height: 120,
            fit: BoxFit.contain,
          ),
          SizedBox(height: 12),
          Text(
            'À propos d’E-SYSTEM CHURCH',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PaletteEsc.texte,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'L’Église sans frontières, la gestion sans limites.',
            textAlign: TextAlign.center,
            style: TextStyle(color: PaletteEsc.texteSecondaire, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _CarteTexte extends StatelessWidget {
  const _CarteTexte({
    this.titre,
    required this.paragraphes,
    this.puces = const [],
  });

  final String? titre;
  final List<String> paragraphes;
  final List<String> puces;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titre != null) ...[
            Text(
              titre!,
              style: const TextStyle(
                color: PaletteEsc.texte,
                fontSize: 15.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
          ],
          for (var i = 0; i < paragraphes.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Text(
              paragraphes[i],
              style: const TextStyle(
                color: PaletteEsc.texte,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ],
          for (final puce in puces) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 7),
                  child: Icon(Icons.circle, size: 6, color: PaletteEsc.bleu),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    puce,
                    style: const TextStyle(
                      color: PaletteEsc.texte,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Phrase finale fournie, milliers d'églises en ambition.
class _CarteFinale extends StatelessWidget {
  const _CarteFinale();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Text(
        'E-SYSTEM CHURCH — Une seule plateforme. Notre ambition : des milliers d’églises. Une foi sans frontières.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: PaletteEsc.texte,
          fontSize: 14,
          fontWeight: FontWeight.bold,
          height: 1.45,
        ),
      ),
    );
  }
}
