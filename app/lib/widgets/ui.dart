import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme.dart';

/// Same line icons as the website (web/src/ui.tsx).
const _paths = {
  'home': '<path d="m3 11 9-8 9 8"/><path d="M5 10v10h14V10M9 20v-6h6v6"/>',
  'route': '<circle cx="6" cy="19" r="2"/><circle cx="18" cy="5" r="2"/><path d="M8 19h3a3 3 0 0 0 3-3V8a3 3 0 0 1 3-3"/>',
  'history': '<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5M12 7v5l3 2"/>',
  'settings': '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
  'bolt': '<path d="m13 2-8 12h7l-1 8 8-12h-7l1-8Z"/>',
  'alert': '<path d="M10.3 3.8 2.7 17a2 2 0 0 0 1.73 3h15.14a2 2 0 0 0 1.73-3L13.7 3.8a2 2 0 0 0-3.4 0Z"/><path d="M12 9v4M12 17h.01"/>',
  'offline': '<path d="M3 3l18 18M8.5 16a6 6 0 0 1 7 0M5 12.5a11 11 0 0 1 4-2.3M14 9.8a11 11 0 0 1 5 2.7M12 20h.01"/>',
  'play': '<path d="M7 4v16l13-8L7 4Z"/>',
  'search': '<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>',
  'target': '<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.5"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>',
};

String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

class VIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color color;
  const VIcon(this.name, {super.key, this.size = 20, this.color = C.text});

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="${hex(color)}" stroke-width="1.8" '
        'stroke-linecap="round" stroke-linejoin="round">${_paths[name]}</svg>',
        width: size,
        height: size,
      );
}

class Brand extends StatelessWidget {
  final bool showName;
  final double size;
  const Brand({super.key, this.showName = true, this.size = 36});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.28),
            color: const Color(0xFF1B242C),
            border: Border.all(color: const Color(0x1FFFFFFF)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset('assets/logo.png', width: size, height: size),
        ),
        if (showName) ...[const SizedBox(width: 10), Text('VOLTRA', style: head(18, weight: FontWeight.w700, spacing: 2.2))],
      ]);
}

/// The rounded panel every section sits in.
class VCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? border;
  final Gradient? gradient;
  final Color color;
  const VCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.border, this.gradient, this.color = C.surface});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: padding,
        decoration: BoxDecoration(
          color: gradient == null ? color : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border ?? C.line),
        ),
        child: child,
      );
}

/// A row of options, one picked. dot = that option is sending right now.
class Choice<T> extends StatelessWidget {
  final List<(T, String, bool)> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final bool framed;
  const Choice({super.key, required this.options, required this.value, required this.onChanged, this.framed = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: framed ? C.surface : C.bg,
          borderRadius: BorderRadius.circular(13),
          border: framed ? Border.all(color: C.line) : null,
        ),
        child: Row(children: [
          for (final (v, text, dot) in options)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  color: v == value ? C.surface3 : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onChanged == null ? null : () => onChanged!(v),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(text, style: body(14, weight: FontWeight.w600, color: v == value ? C.text : C.muted)),
                          ),
                        ),
                        if (dot) ...[
                          const SizedBox(width: 8),
                          Semantics(label: 'sending now', child: const _Dot(C.green, 7)),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class _Dot extends StatelessWidget {
  final Color color;
  final double size;
  const _Dot(this.color, this.size);
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

Widget dot(Color color, [double size = 7]) => _Dot(color, size);

class ToggleRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const ToggleRow({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => onChanged(!value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Expanded(child: Text(label, style: body(15))),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 44,
              height: 26,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: value ? C.green : C.surface3, borderRadius: BorderRadius.circular(20)),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: _Dot(value ? const Color(0xFF07120B) : C.muted, 20),
              ),
            ),
          ]),
        ),
      );
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final String? icon;
  final VoidCallback? onPressed;
  final bool compact;
  const PrimaryButton({super.key, required this.label, this.icon, this.onPressed, this.compact = false});

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onPressed == null ? 0.45 : 1,
        child: Material(
          color: C.green,
          borderRadius: BorderRadius.circular(compact ? 12 : 16),
          child: InkWell(
            borderRadius: BorderRadius.circular(compact ? 12 : 16),
            onTap: onPressed,
            child: Container(
              constraints: BoxConstraints(minHeight: compact ? 46 : 52),
              padding: const EdgeInsets.symmetric(horizontal: 26),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[VIcon(icon!, size: 18, color: const Color(0xFF06130B)), const SizedBox(width: 9)],
                Text(label, style: body(15, weight: FontWeight.w700, color: const Color(0xFF06130B))),
              ]),
            ),
          ),
        ),
      );
}

class SecondaryButton extends StatelessWidget {
  final String? label;
  final String? icon;
  final VoidCallback? onPressed;
  final bool pressed;
  final String? tooltip;
  const SecondaryButton({super.key, this.label, this.icon, this.onPressed, this.pressed = false, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final b = Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Material(
        color: pressed ? const Color(0x3351EF89) : const Color(0x1451EF89),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0x4D51EF89))),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46, minWidth: 46),
            padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 18),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: label == null
                  ? VIcon(icon!, size: 18, color: C.green)
                  : Text(label!, style: body(15, weight: FontWeight.w600, color: C.green)),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// A label above a value, as in the website's <dl> strips.
class Fact extends StatelessWidget {
  final String label, value;
  final double size;
  const Fact(this.label, this.value, {super.key, this.size = 18});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: body(13, color: C.muted)),
        Text(value, style: head(size, height: 1.3), maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
      ]);
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Color color;
  const SectionTitle(this.text, {super.key, this.color = C.soft});
  @override
  Widget build(BuildContext context) => Text(text, style: head(15, color: color));
}

/// A tinted status panel: the big heading at the top of Home and Trip.
class StatusCard extends StatelessWidget {
  final Color tone;
  final Widget child;
  const StatusCard({super.key, required this.tone, required this.child});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: tone.withValues(alpha: 0.3)),
          gradient: LinearGradient(
            colors: [Color.alphaBlend(tone.withValues(alpha: 0.15), C.surface), C.surface],
            stops: const [0, 0.75],
            begin: const Alignment(-1, -0.4),
            end: const Alignment(1, 0.4),
          ),
        ),
        child: child,
      );
}
