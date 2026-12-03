import 'package:flutter/foundation.dart';

/// Identificativi AdMob di FamilyRecipes. Finché le unità vere non ci sono (vuote), si usano quelle di
/// prova di Google: gli annunci si vedono con la scritta «Test Ad» e non pagano.
/// Da creare su admob.google.com (app FamilyRecipes Android e iOS, unità: apertura app, con premio, nativo).
class AdsConfig {
  // ID app (vanno anche nel manifest Android e nell'Info.plist: li mettono tool/patch_android.py e patch_ios.py).
  static const String androidAppId = 'ca-app-pub-6901766595403947~4176962739';
  static const String iosAppId = 'ca-app-pub-6901766595403947~4456823470';
  static const String androidAppOpen = 'ca-app-pub-6901766595403947/6986336787';
  static const String iosAppOpen = 'ca-app-pub-6901766595403947/2408797521';
  static const String androidRewarded = 'ca-app-pub-6901766595403947/2393107778';
  static const String iosRewarded = 'ca-app-pub-6901766595403947/4843389170';
  static const String androidNative = 'ca-app-pub-6901766595403947/2089233326';
  static const String iosNative = 'ca-app-pub-6901766595403947/8922234989';

  /// true: sempre annunci di prova (anche se ci sono le unità vere), e regole più rapide per provarli.
  static const bool testBuild = false;

  // Unità e app di prova pubbliche di Google.
  static const String testAndroidAppId = 'ca-app-pub-3940256099942544~3347511713';
  static const String testIosAppId = 'ca-app-pub-3940256099942544~1458002511';
  static const String testAndroidAppOpen = 'ca-app-pub-3940256099942544/9257395921';
  static const String testIosAppOpen = 'ca-app-pub-3940256099942544/5575463023';
  static const String testAndroidRewarded = 'ca-app-pub-3940256099942544/5224354917';
  static const String testIosRewarded = 'ca-app-pub-3940256099942544/1712485313';
  static const String testAndroidNative = 'ca-app-pub-3940256099942544/2247696110';
  static const String testIosNative = 'ca-app-pub-3940256099942544/3986624511';

  static const String googleTestPublisher = 'ca-app-pub-3940256099942544';

  /// Annunci di prova: unità vere assenti o build di prova.
  static bool get usingTestIds =>
      testBuild || (defaultTargetPlatform == TargetPlatform.iOS ? iosAppId : androidAppId).isEmpty;

  /// Unità da usare: quella vera se c'è (e non è una build di prova), altrimenti quella di prova.
  static String pick(String real, String test) => (testBuild || real.isEmpty) ? test : real;
}
