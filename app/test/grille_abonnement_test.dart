import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/services/http_api_service.dart';
import 'package:esystem_church/widgets/plan_abonnement_smart.dart';

const plans = [
  PlanAbonnement(code:'gratuit',nom:'Gratuit',membresMax:50,annexesMax:0,stockageOctets:536870912,prixAnnuelFcfa:0,publicationEnseignements:false),
  PlanAbonnement(code:'mission',nom:'Mission',membresMax:500,annexesMax:1,stockageOctets:0,prixAnnuelFcfa:60000,prixAnnuelCad:348,publicationEnseignements:true),
  PlanAbonnement(code:'base',nom:'Base',membresMax:5000,annexesMax:5,stockageOctets:10737418240,prixAnnuelFcfa:150000,prixAnnuelCad:708,publicationEnseignements:true),
];

void main(){
 test('grâce cinq jours',()=>expect(dureeGraceJours,5));
 test('grille ajustée Base',()=>expect(tarifsAbonnement,{1:150000,3:405000,10:1200000}));
 test('grille Canada CAD Million taxes',(){
   final plan=PlanAbonnement.fromJson({'code':'sur_mesure','nom':'Sur mesure','prix_annuel_fcfa':2500000,'prix_annuel_cad':7500,'prix_million_fcfa':8000000,'prix_million_cad':20000,'taxes_en_sus_cad':true,'prix_durees_cad':{'1':7500,'3':20250,'10':60000}});
   expect(plan.prixAnnuelCad,7500);
   expect(plan.prixMillionFcfa,8000000);
   expect(plan.prixMillionCad,20000);
   expect(plan.taxesEnSusCad,isTrue);
   expect(plan.prixDureeCad(3),20250);
 });
 testWidgets('iOS gratuit seulement, antérieur continue',(tester)async{
   tester.view.physicalSize=const Size(390,844); tester.view.devicePixelRatio=1;
   addTearDown(tester.view.reset);
   const abo=Abonnement(estAnnexe:false,statut:'expire',plan:'base',planCode:'base',
     montantFcfa:200000,essaiJours:30,lectureSeule:false,plans:plans,
     usage:UsageAbonnement(membres:40,annexes:0,stockageOctets:0));
   await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Padding(
     padding:EdgeInsets.all(14),child:PlanIosGratuit(abonnement:abo)))));
   expect(find.text('Gratuit'),findsOneWidget);
   expect(find.textContaining('Votre accès continue sur cet appareil'),findsOneWidget);
   expect(find.textContaining('abonnement en cours peut continuer'),findsOneWidget);
   expect(find.textContaining('lecture seule'),findsNothing);
   expect(find.textContaining('FCFA'),findsNothing);
   expect(find.textContaining('Payer'),findsNothing);
   await expectLater(find.byType(PlanIosGratuit),
     matchesGoldenFile('goldens/abonnement_ios_gratuit_390.png'));
 });
 test('iOS natif déclaré au serveur, accès continu',()async{
   debugDefaultTargetPlatformOverride=TargetPlatform.iOS;
   addTearDown(()=>debugDefaultTargetPlatformOverride=null);
   String? plateforme;
   final api=HttpApiService(baseUrl:'https://exemple.test',client:MockClient((req)async{
     plateforme=req.headers['x-esystem-platform'];
     return http.Response(jsonEncode({'est_annexe':false,'abonnement':{
       'statut':'expire','plan':'base','plan_code':'base','montant_fcfa':200000,
       'essai_jours':30,'lecture_seule':false}}),200,
       headers:{'content-type':'application/json'});
   }));
   final abo=await api.getMonAbonnement();
   expect(plateforme,'ios');
   expect(abo.lectureSeule,isFalse);
 });
 testWidgets('comparer Canada CAD taxes en sus',(tester)async{
   tester.view.physicalSize=const Size(390,844); tester.view.devicePixelRatio=1;
   addTearDown(tester.view.reset);
   await tester.pumpWidget(MaterialApp(home:Scaffold(body:Padding(
     padding:const EdgeInsets.all(14),
     child:PlanAbonnementSmart(actuel:plans[0],recommande:plans[2],plans:plans,
       usage:const UsageAbonnement(membres:50,annexes:0,stockageOctets:0),
       planChoisi:'base',devise:'CAD',onChoisir:(_){})))));
   await tester.tap(find.text('Changer'));
   await tester.pumpAndSettle();
   expect(find.text('708 CAD'),findsOneWidget);
   expect(find.textContaining('Taxes en sus'),findsWidgets);
 });
 testWidgets('smart usage recommandé comparer',(tester)async{
   tester.view.physicalSize=const Size(390,844); tester.view.devicePixelRatio=1;
   addTearDown(tester.view.reset);
   await tester.pumpWidget(MaterialApp(home:Scaffold(body:Padding(
     padding:const EdgeInsets.all(14),
     child:PlanAbonnementSmart(actuel:plans[0],recommande:plans[1],plans:plans,
       usage:const UsageAbonnement(membres:50,annexes:0,stockageOctets:0),
       planChoisi:'mission',onChoisir:(_){})))));
   expect(find.text('Plafond atteint, ajouts verrouillés.'),findsOneWidget);
   expect(find.textContaining('Publication des enseignements fermée'),findsOneWidget);
   expect(find.text('Changer'),findsOneWidget);
   await expectLater(find.byType(PlanAbonnementSmart),
     matchesGoldenFile('goldens/abonnement_smart_gratuit_390.png'));
 });
}
