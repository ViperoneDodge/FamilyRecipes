import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../ads_config.dart';
import '../nav.dart';
import '../platform.dart';
import '../widgets/ad_interlude.dart';

/// Regole della pubblicità (come MyFleetManager).
/// - Apertura: al massimo una ogni [gap] e [maxPerDay] al giorno, mai con Pro.
/// - Video con premio: ogni [adsPerLevel] video si sale di un livello, fino a [maxLevel]:
///   livello 1 = una ricetta in più per categoria e una categoria in più (a scelta);
///   livello 2 = altre due ricette per categoria e due menù degli eventi in più. Per sempre.
class AdsRules {
  static const Duration gap = AdsConfig.testBuild ? Duration(minutes: 5) : Duration(hours: 2);
  static const Duration newUser = Duration.zero;
  static const int maxPerDay = 5;

  static int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static const int adsPerLevel = 10;
  static const int maxLevel = 2;

  /// Ricette in più per categoria e menù in più, per livello.
  static int extraRecipes(int level) => level >= 2 ? 3 : (level >= 1 ? 1 : 0);
  static int extraEvents(int level) => level >= 2 ? 2 : 0;

  /// Dopo un video guardato fino in fondo.
  static ({int level, int progress}) afterReward(int level, int progress) {
    if (level >= maxLevel) return (level: level, progress: 0);
    final p = progress + 1;
    return p >= adsPerLevel ? (level: level + 1, progress: 0) : (level: level, progress: p);
  }

  static bool allowed({
    required bool hasSession,
    required bool pro,
    required bool locked,
    required int firstSeen,
    required int lastShown,
    required DateTime now,
    int shownToday = 0,
  }) {
    if (!hasSession || pro || locked || firstSeen == 0) return false;
    if (shownToday >= maxPerDay) return false;
    final t = now.millisecondsSinceEpoch;
    final age = t - firstSeen;
    if (age >= 0 && age < newUser.inMilliseconds) return false;
    final since = t - lastShown;
    if (since < 0) return -since > gap.inMilliseconds;
    return since >= gap.inMilliseconds;
  }
}

class AdsService {
  AdsService._();

  static final AdsService instance = AdsService._();

  static bool get supported => !kIsWeb && (isAndroid || isIOS);

  static const Duration _expiry = Duration(hours: 4);
  static const Duration _nativeExpiry = Duration(hours: 1);
  static const Duration openingWait = Duration(seconds: 12);

  bool _started = false;
  bool _ready = false;
  bool _loading = false;
  bool _showing = false;
  AppOpenAd? _ad;
  NativeAd? _native;
  DateTime? _loadedAt;
  VoidCallback? _pendingShown;
  DateTime? _pendingUntil;
  bool privacyRequired = false;
  VoidCallback? onChanged;

  String get _unit => isIOS
      ? AdsConfig.pick(AdsConfig.iosAppOpen, AdsConfig.testIosAppOpen)
      : AdsConfig.pick(AdsConfig.androidAppOpen, AdsConfig.testAndroidAppOpen);

  String get _nativeUnit => isIOS
      ? AdsConfig.pick(AdsConfig.iosNative, AdsConfig.testIosNative)
      : AdsConfig.pick(AdsConfig.androidNative, AdsConfig.testAndroidNative);

  bool get _useNative => _nativeUnit.isNotEmpty;

  String get _rewardedUnit => isIOS
      ? AdsConfig.pick(AdsConfig.iosRewarded, AdsConfig.testIosRewarded)
      : AdsConfig.pick(AdsConfig.androidRewarded, AdsConfig.testAndroidRewarded);

  RewardedAd? _rewarded;
  bool _rewardedLoading = false;
  bool _wantRewarded = false;

  bool get rewardedReady => _rewarded != null;

  bool get rewardedLoading => _rewardedLoading || _retry != null;

  String? rewardedError;
  String? appOpenError;
  int _failures = 0;
  Timer? _retry;
  int _gen = 0;
  DateTime? _loadStarted;

  bool get rewardedFailed => !rewardedReady && !rewardedLoading && rewardedError != null;

  String get status {
    if (!supported) return 'non disponibile';
    if (!_started) return 'non avviata';
    if (!_ready) return 'in attesa del consenso';
    return [
      'apertura${_useNative ? ' (nativo)' : ''} ${_fresh ? 'pronta' : (_loading ? 'in caricamento' : 'assente')}${appOpenError == null ? '' : ' (errore: $appOpenError)'}',
      'premio ${rewardedReady ? 'pronto' : (rewardedLoading ? 'in caricamento${_loadStarted == null ? '' : ' da ${DateTime.now().difference(_loadStarted!).inSeconds} s'}' : 'assente')}${rewardedError == null ? '' : ' (errore: $rewardedError)'}',
      if (AdsConfig.usingTestIds) 'annunci di prova',
    ].join(' · ');
  }

  void preloadRewarded() {
    if (!supported) return;
    _wantRewarded = true;
    start();
    if (!_ready) {
      rewardedError ??= 'pubblicità non ancora pronta';
      return;
    }
    if (_rewarded != null) return;
    if (_rewardedLoading) {
      final since = _loadStarted;
      if (since == null || DateTime.now().difference(since) < const Duration(seconds: 35)) return;
    }
    final gen = ++_gen;
    _rewardedLoading = true;
    _loadStarted = DateTime.now();
    onChanged?.call();
    late final Timer guard;
    var settled = false;
    void failed(String why) {
      if (settled || gen != _gen) return;
      settled = true;
      guard.cancel();
      _rewardedLoading = false;
      _loadStarted = null;
      rewardedError = why;
      _failures++;
      if (_failures <= 3) {
        _retry?.cancel();
        _retry = Timer(Duration(seconds: 5 * _failures), () {
          _retry = null;
          preloadRewarded();
        });
      }
      onChanged?.call();
    }

    guard = Timer(const Duration(seconds: 30), () => failed('tempo scaduto'));
    try {
      RewardedAd.load(
        adUnitId: _rewardedUnit,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (settled || gen != _gen) {
              ad.dispose();
              return;
            }
            settled = true;
            guard.cancel();
            _rewarded = ad;
            _rewardedLoading = false;
            _loadStarted = null;
            _failures = 0;
            rewardedError = null;
            onChanged?.call();
          },
          onAdFailedToLoad: (e) => failed('${e.code} ${e.message}'),
        ),
      ).catchError((Object e) => failed('$e'));
    } catch (e) {
      failed('$e');
    }
  }

  void reloadRewarded() {
    if (_rewarded != null) return;
    _retry?.cancel();
    _retry = null;
    _failures = 0;
    _gen++;
    _rewardedLoading = false;
    _loadStarted = null;
    preloadRewarded();
  }

  Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (ad == null || _showing) {
      if (_retry == null) _failures = 0;
      preloadRewarded();
      return false;
    }
    _rewarded = null;
    _showing = true;
    var earned = false;
    final done = Completer<bool>();
    Timer? guard;
    var closed = false;
    void finish(Ad a) {
      guard?.cancel();
      if (closed) return;
      closed = true;
      _showing = false;
      a.dispose();
      _failures = 0;
      Timer(const Duration(seconds: 1), reloadRewarded);
      if (!done.isCompleted) done.complete(earned);
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => guard?.cancel(),
      onAdDismissedFullScreenContent: finish,
      onAdFailedToShowFullScreenContent: (a, e) {
        rewardedError = '${e.code} ${e.message}';
        finish(a);
      },
    );
    guard = Timer(const Duration(seconds: 15), () => finish(ad));
    try {
      await ad.show(onUserEarnedReward: (_, __) => earned = true);
    } catch (e) {
      rewardedError = '$e';
      finish(ad);
    }
    return done.future;
  }

  bool get showing => _showing;

  Future<void> start() async {
    if (!supported || _started) return;
    _started = true;
    final params = ConsentRequestParameters();
    ConsentInformation.instance.requestConsentInfoUpdate(params, () async {
      await ConsentForm.loadAndShowConsentFormIfRequired((_) async => _afterConsent());
    }, (_) async => _afterConsent());
  }

  Future<void> _afterConsent() async {
    try {
      privacyRequired = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
      onChanged?.call();
      if (_ready || !await ConsentInformation.instance.canRequestAds()) return;
      await MobileAds.instance.initialize();
      _ready = true;
      rewardedError = null;
      _load();
      if (_wantRewarded) preloadRewarded();
    } catch (_) {}
  }

  void _loaded() {
    _loadedAt = DateTime.now();
    _loading = false;
    appOpenError = null;
    final p = _pendingShown;
    final until = _pendingUntil;
    _pendingShown = null;
    if (p != null && until != null && DateTime.now().isBefore(until)) showIfReady(p);
  }

  void _failed(String error) {
    _loading = false;
    _pendingShown = null;
    appOpenError = error;
  }

  void _load() {
    if (!_ready || _loading || _fresh) return;
    _loading = true;
    _native?.dispose();
    _native = null;
    if (_useNative) {
      NativeAd(
        adUnitId: _nativeUnit,
        request: const AdRequest(),
        nativeTemplateStyle: AdInterlude.templateStyle,
        listener: NativeAdListener(
          onAdLoaded: (ad) {
            _native = ad as NativeAd;
            _loaded();
          },
          onAdFailedToLoad: (ad, e) {
            ad.dispose();
            _failed('${e.code} ${e.message}');
          },
        ),
      ).load();
      return;
    }
    AppOpenAd.load(
      adUnitId: _unit,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loaded();
        },
        onAdFailedToLoad: (e) => _failed('${e.code} ${e.message}'),
      ),
    );
  }

  bool get _fresh => _useNative
      ? _native != null && _loadedAt != null && DateTime.now().difference(_loadedAt!) < _nativeExpiry
      : _ad != null && _loadedAt != null && DateTime.now().difference(_loadedAt!) < _expiry;

  bool showWhenReady(VoidCallback onShown, {Duration wait = openingWait}) {
    if (showIfReady(onShown)) return true;
    if (_showing) return false;
    _pendingShown = onShown;
    _pendingUntil = DateTime.now().add(wait);
    return false;
  }

  bool showIfReady(VoidCallback onShown) {
    if (!_fresh || _showing) {
      _load();
      return false;
    }
    if (_useNative) return _showNative(onShown);
    final ad = _ad!;
    _ad = null;
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => onShown(),
      onAdDismissedFullScreenContent: (a) {
        _showing = false;
        a.dispose();
        _load();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        _showing = false;
        a.dispose();
        _load();
      },
    );
    ad.show();
    return true;
  }

  bool _showNative(VoidCallback onShown) {
    final nav = appNavigator.currentState;
    final ad = _native;
    if (nav == null || ad == null) return false;
    _native = null;
    _showing = true;
    nav
        .push(PageRouteBuilder<void>(
          pageBuilder: (_, __, ___) => AdInterlude(ad: ad),
          transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
        ))
        .whenComplete(() {
      _showing = false;
      ad.dispose();
      _load();
    });
    onShown();
    return true;
  }

  Future<void> showPrivacyOptions() async {
    if (!supported) return;
    try {
      await ConsentForm.showPrivacyOptionsForm((_) {});
    } catch (_) {}
  }
}
