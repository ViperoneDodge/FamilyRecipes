import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../l10n.dart';
import '../nav.dart';
import '../screens/pro_screen.dart';

class AdInterlude extends StatefulWidget {
  final NativeAd? ad;
  final Widget? content;
  const AdInterlude({super.key, this.ad, this.content});

  static const Color background = Color(0xFF1C1822);
  static const Color band = Color(0xFFFFC107);
  static const Color action = Color(0xFF0257C3);

  static NativeTemplateStyle get templateStyle => NativeTemplateStyle(
        templateType: TemplateType.medium,
        mainBackgroundColor: Colors.white,
        cornerRadius: 14,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: action,
          style: NativeTemplateFontStyle.bold,
          size: 16,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF191923),
          style: NativeTemplateFontStyle.bold,
          size: 17,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF3C3C4B),
          style: NativeTemplateFontStyle.normal,
          size: 14,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF5A5A64),
          style: NativeTemplateFontStyle.normal,
          size: 13,
        ),
      );

  @override
  State<AdInterlude> createState() => _AdInterludeState();
}

class _AdInterludeState extends State<AdInterlude> {
  static const int _wait = 3;
  int _left = _wait;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = math.max(0, _left - 1));
      if (_left == 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  void _openPro() {
    _close();
    appNavigator.currentState?.push(MaterialPageRoute(builder: (_) => const ProScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final canClose = _left == 0;
    return PopScope(
      canPop: canClose,
      child: Scaffold(
        backgroundColor: AdInterlude.background,
        body: CustomPaint(
          painter: _Stripes(),
          child: SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              // Schermi bassi o testo grande: l'annuncio si rimpicciolisce (minimo 220) invece di sbordare.
              final adHeight = (box.maxHeight - 390).clamp(220.0, 420.0);
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: AdInterlude.band,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          tr('ad.label').toUpperCase(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                            color: Color(0xFF281E0A),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('ad.notPart'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: Color(0xFFE6E1F0)),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
                        ),
                        child: SizedBox(height: adHeight, child: widget.ad != null ? AdWidget(ad: widget.ad!) : widget.content),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: canClose ? _close : null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white60,
                            backgroundColor: const Color(0xFF464054),
                            side: const BorderSide(color: Color(0xFFAAA5B9)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            canClose ? tr('common.close') : tr('ad.closeIn', {'n': _left}),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _openPro,
                        icon: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.asset('assets/icon.png', width: 28, height: 28),
                        ),
                        label: Text(
                          tr('ad.removePro'),
                          style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 15),
                        ),
                      ),
                    ]),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 9;
    for (double x = -size.height; x < size.width; x += 34) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
