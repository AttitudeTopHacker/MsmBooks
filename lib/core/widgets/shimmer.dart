import 'package:flutter/material.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/glass_card.dart';

/// Returns `true` when executed inside Flutter's widget test harness so
/// decorative looping animations play one finite pass instead of stalling
/// `tester.pumpAndSettle()`.
bool get isRunningInWidgetTest => WidgetsBinding.instance.runtimeType
    .toString()
    .endsWith('TestWidgetsFlutterBinding');

/// Smooth diagonal light-sweep shimmer overlay using `ShaderMask`.
class ShimmerEffect extends StatefulWidget {
  const ShimmerEffect({
    super.key,
    required this.child,
    this.baseColor,
    this.highlightColor,
    this.duration = const Duration(milliseconds: 1450),
    this.repeat = true,
  });

  final Widget child;
  final Color? baseColor;
  final Color? highlightColor;
  final Duration duration;
  final bool repeat;

  @override
  State<ShimmerEffect> createState() => _ShimmerEffectState();
}

class _ShimmerEffectState extends State<ShimmerEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ShimmerEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.repeat != widget.repeat) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.repeat && !isRunningInWidgetTest) {
      _controller.repeat();
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.baseColor ??
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72);
    final highlight =
        widget.highlightColor ?? const Color(0xFFFFECC2);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final slidePercent = _controller.value * 2.0 - 0.5;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                base,
                base,
                highlight,
                base,
                base,
              ],
              stops: const [0.0, 0.34, 0.5, 0.66, 1.0],
              transform: _SlidingGradientTransform(slidePercent: slidePercent),
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  const _SlidingGradientTransform({required this.slidePercent});

  final double slidePercent;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * slidePercent, 0.0, 0.0);
  }
}

/// Shimmering organisation signature badge (`msm.movin`) styled in Royal
/// Emerald & Gold for headers and the splash screen.
class OrganizationShimmerBadge extends StatelessWidget {
  const OrganizationShimmerBadge({
    super.key,
    this.text = AppConstants.organization,
    this.fontSize = 9.5,
    this.showBorderPill = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
  });

  final String text;
  final double fontSize;
  final bool showBorderPill;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    final inner = ShimmerEffect(
      duration: const Duration(milliseconds: 2200),
      baseColor: palette.goldAccent.withValues(alpha: 0.78),
      highlightColor: const Color(0xFFFFF5D6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            size: fontSize + 0.5,
            color: palette.goldAccent,
          ),
          const SizedBox(width: 3.5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.35,
                height: 1.15,
                color: palette.goldAccent,
              ),
            ),
          ),
        ],
      ),
    );

    if (!showBorderPill) return inner;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.spineStart.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: palette.goldAccent.withValues(alpha: 0.32),
        ),
      ),
      child: inner,
    );
  }
}

/// Responsive skeleton grid mirroring the Nested Glass Bookmark Cards while
/// books are loading from local SQLite or initial Supabase sync.
class BookCardShimmerGrid extends StatelessWidget {
  const BookCardShimmerGrid({
    super.key,
    this.cardHeight = 224,
    this.bottomPadding = 28,
  });

  final double cardHeight;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1020
            ? 3
            : width >= 660
                ? 2
                : 1;
        final count = crossAxisCount == 1 ? 3 : crossAxisCount * 2;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: GridView.builder(
              key: const Key('book_card_shimmer_grid'),
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                mainAxisExtent: cardHeight,
              ),
              itemCount: count,
              itemBuilder: (_, _) => const _ShimmerBookCard(),
            ),
          ),
        );
      },
    );
  }
}

class _ShimmerBookCard extends StatelessWidget {
  const _ShimmerBookCard();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final base = Colors.white.withValues(alpha: 0.08);
    final highlight = palette.goldAccent.withValues(alpha: 0.24);

    return GlassCard(
      borderRadius: 22,
      blurSigma: 18,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      child: ShimmerEffect(
        baseColor: base,
        highlightColor: highlight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: _SkeletonBlock(width: 98, height: 24, radius: 999),
                ),
                const Spacer(),
                Container(
                  width: 62,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Align(
              alignment: Alignment.centerRight,
              child: _SkeletonBlock(width: 126, height: 18, radius: 8),
            ),
            const SizedBox(height: 14),
            const Align(
              alignment: Alignment.centerLeft,
              child: _SkeletonBlock(width: 176, height: 16, radius: 7),
            ),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: _SkeletonBlock(width: 132, height: 10, radius: 6),
            ),
            const Spacer(),
            Divider(
              color: Colors.white.withValues(alpha: 0.08),
              height: 18,
            ),
            const Row(
              children: [
                _SkeletonBlock(width: 90, height: 12, radius: 6),
                Spacer(),
                _SkeletonBlock(width: 74, height: 12, radius: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    required this.width,
    required this.height,
    required this.radius,
  });

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Real-time frosted progress card displayed during book upload, batch JSON
/// import, publishing, or cloud synchronization.
class UploadProgressCard extends StatelessWidget {
  const UploadProgressCard({
    super.key,
    required this.stage,
    this.detail,
    this.fraction,
    this.margin,
  });

  final String stage;
  final String? detail;
  final double? fraction;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final pct = fraction == null
        ? null
        : (fraction!.clamp(0.0, 1.0) * 100).round();

    return GlassCard(
      margin: margin,
      borderRadius: 16,
      blurSigma: 16,
      highlighted: true,
      highlightColor: palette.emeraldAccent,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: palette.emeraldAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.cloud_upload_rounded,
                  size: 17,
                  color: palette.emeraldAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (detail != null && detail!.trim().isNotEmpty)
                      Text(
                        detail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedInk,
                        ),
                      ),
                  ],
                ),
              ),
              if (pct != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.goldAccent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: palette.goldAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '$pct%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: palette.goldAccent,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraction?.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(palette.emeraldAccent),
            ),
          ),
        ],
      ),
    );
  }
}
