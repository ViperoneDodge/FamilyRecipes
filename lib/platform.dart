import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

bool get isAndroid => !kIsWeb && Platform.isAndroid;

bool get isIOS => !kIsWeb && Platform.isIOS;

bool get isMobile => isAndroid || isIOS;

/// Versione di prova per PC: niente pubblicità, acquisti, push, avvisi, accesso Google.
bool get isWindows => !kIsWeb && Platform.isWindows;

String get platformName => kIsWeb ? 'web' : (isIOS ? 'ios' : (isAndroid ? 'android' : Platform.operatingSystem));
