/// Identificativi AdMob di FamilyRecipes. Finché le unità vere non ci sono (vuote), si usano quelle di
/// prova di Google: gli annunci si vedono con la scritta «Test Ad» e non pagano.
/// Da creare su admob.google.com (app FamilyRecipes Android e iOS, unità: apertura app, con premio, nativo).
class AdsConfig {
  // ID app (vanno anche nel manifest Android e nell'Info.plist: li mettono tool/patch_android.py e patch_ios.py).
  static const String androidAppId = '';
  static const String iosAppId = '';
  static const String androidAppOpen = '';
  static const String iosAppOpen = '';
  static const String androidRewarded = '';
  static const String iosRewarded = '';
  static const String androidNative = '';
  static const String iosNative = '';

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
  static bool get usingTestIds => testBuild || androidAppId.isEmpty || iosAppId.isEmpty;

  /// Unità da usare: quella vera se c'è (e non è una build di prova), altrimenti quella di prova.
  static String pick(String real, String test) => (testBuild || real.isEmpty) ? test : real;
}
