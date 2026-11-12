import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Web/masaüstünde yatay listeleri kaydırılabilir yapar.
///
/// Varsayılan Flutter davranışı yalnız dokunmayla sürüklemeye izin verir; web'de
/// fare tekerleği dikey kaydırdığı için yatay şeritler (kategoriler, salon
/// kartları, tarih şeridi) fareyle **hiç** hareket etmiyordu. Bu davranış:
/// * fare/trackpad ile sürüklemeyi açar,
/// * dikey tekerlek hareketini yatay kaydırmaya çevirir,
/// * görünür kaydırma çubuğu gösterir (kaydırılabilir olduğu anlaşılsın).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.unknown,
      };
}

/// Yatay kaydırma kabuğu: `builder` verilen `ScrollController`'ı liste/şeride verir.
///
/// ```dart
/// HScroll(
///   height: 92,
///   builder: (context, controller) => ListView.builder(
///     controller: controller,
///     scrollDirection: Axis.horizontal,
///     itemCount: 10,
///     itemBuilder: ...,
///   ),
/// )
/// ```
class HScroll extends StatefulWidget {
  final Widget Function(BuildContext context, ScrollController controller) builder;
  final double? height;
  final bool showScrollbar;
  final EdgeInsetsGeometry scrollbarPadding;

  const HScroll({
    super.key,
    required this.builder,
    this.height,
    this.showScrollbar = true,
    this.scrollbarPadding = const EdgeInsets.only(bottom: 2),
  });

  @override
  State<HScroll> createState() => _HScrollState();
}

class _HScrollState extends State<HScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Dikey tekerlek deltasını yatay kaydırmaya çevirir. `pointerSignalResolver`
  /// kullanılıyor: aksi hâlde olay hem burada hem üstteki dikey listede işlenip
  /// sayfa ile şerit birlikte kayıyordu.
  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;

    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (PointerSignalEvent resolved) {
        final scroll = resolved as PointerScrollEvent;
        if (!_controller.hasClients) return;
        final delta = scroll.scrollDelta.dx != 0
            ? scroll.scrollDelta.dx
            : scroll.scrollDelta.dy;
        if (delta == 0) return;
        final position = _controller.position;
        final target = (_controller.offset + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        _controller.jumpTo(target);
      },
    );
  }

  bool get _desktopLike {
    if (kIsWeb) return true;
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
        return true;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(context, _controller);
    final colors = AppColors.of(context);
    // NOT: Scrollbar içerik üzerine çizilir (layout payı almaz). Buraya padding
    // eklemek kategori çipinde 2px RenderFlex taşmasına yol açtı; ekleme.
    // İnce ama görünür çubuk: "sağda devamı var" ipucu. Varsayılan gri çubuk
    // krem zeminde kayboluyordu.
    final content = widget.showScrollbar
        ? ScrollbarTheme(
            data: ScrollbarThemeData(
              thumbColor: WidgetStatePropertyAll(colors.primary.withValues(alpha: 0.45)),
              trackColor: WidgetStatePropertyAll(colors.secondary.withValues(alpha: 0.35)),
              thumbVisibility: WidgetStatePropertyAll(_desktopLike),
              thickness: const WidgetStatePropertyAll(5),
              radius: const Radius.circular(4),
            ),
            child: Scrollbar(
              controller: _controller,
              thumbVisibility: _desktopLike,
              scrollbarOrientation: ScrollbarOrientation.bottom,
              thickness: 5,
              radius: const Radius.circular(4),
              child: child,
            ),
          )
        : child;

    final sized = widget.height == null
        ? content
        : SizedBox(height: widget.height, child: content);

    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: ScrollConfiguration(
        behavior: const AppScrollBehavior(),
        child: sized,
      ),
    );
  }
}
