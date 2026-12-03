import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/lucide_icons.dart';

/// Frosted glass container inspired by modern mobile photo studios.
class FrostedGlassBox extends StatelessWidget {
  const FrostedGlassBox({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.borderColor,
    this.backgroundColor,
    this.blurSigma = 12.0,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final radius = borderRadius ?? BorderRadius.circular(22);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: backgroundColor ?? c.dockBg,
            borderRadius: radius,
            border: Border.all(color: borderColor ?? c.borderStrong),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Elevated studio inspector card with optional Lucide leading icon, uppercase
/// tracked title, and trailing action widget.
class StudioCard extends StatelessWidget {
  const StudioCard({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: c.accent),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.titleColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.75,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 11),
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// Crisp Lucide-icon button supporting secondary, accent, and danger styles.
class StudioButton extends StatelessWidget {
  const StudioButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.compact = false,
    this.isPrimaryAccent = false,
    this.isDanger = false,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool compact;
  final bool isPrimaryAccent;
  final bool isDanger;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final Color bg;
    final Color fg;
    final Color border;

    if (isDanger) {
      bg = c.danger.withValues(alpha: 0.13);
      fg = c.danger;
      border = c.danger.withValues(alpha: 0.36);
    } else if (isPrimaryAccent) {
      bg = c.accentStrong;
      fg = Colors.white;
      border = c.accent.withValues(alpha: 0.55);
    } else if (active) {
      bg = c.accentSoft;
      fg = c.titleColor;
      border = c.accent;
    } else {
      bg = c.panel2;
      fg = c.text;
      border = c.borderStrong;
    }

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6.5 : 8.5,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: compact ? 14 : 15.5, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: compact ? 11.5 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact square icon button for toolbars and card headers.
class StudioIconButton extends StatelessWidget {
  const StudioIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 34.0,
    this.iconSize = 16.0,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? c.accentSoft : c.panel2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: active ? c.accent : c.borderStrong),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: iconSize,
              color: active ? c.accent : c.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Precision slider row with live tabular-figures badge pill.
class StudioSliderRow extends StatelessWidget {
  const StudioSliderRow({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.icon,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final IconData? icon;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13.5, color: c.muted),
              const SizedBox(width: 5),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                valueText,
                style: TextStyle(
                  color: c.titleColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 28,
          child: Slider(
            min: min,
            max: max,
            divisions: divisions,
            value: value.clamp(min, max),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// Text field synced externally while unfocused so typing never jumps cursor.
class StudioTextField extends StatefulWidget {
  const StudioTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onSubmittedOrChanged,
    this.hintText,
    this.maxLines = 1,
    this.keyboardType,
    this.prefixIcon,
  });

  final String label;
  final String value;
  final ValueChanged<String> onSubmittedOrChanged;
  final String? hintText;
  final int maxLines;
  final TextInputType? keyboardType;
  final IconData? prefixIcon;

  @override
  State<StudioTextField> createState() => _StudioTextFieldState();
}

class _StudioTextFieldState extends State<StudioTextField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value);
    _focus = FocusNode();
  }

  @override
  void didUpdateWidget(covariant StudioTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != _ctrl.text) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            color: c.muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          maxLines: widget.maxLines,
          keyboardType: widget.keyboardType,
          style: TextStyle(color: c.text, fontSize: 12),
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: widget.prefixIcon != null
                ? Icon(widget.prefixIcon, size: 15, color: c.muted)
                : null,
            prefixIconConstraints: widget.prefixIcon != null
                ? const BoxConstraints(minWidth: 34, minHeight: 34)
                : null,
          ),
          onChanged: widget.onSubmittedOrChanged,
          onSubmitted: widget.onSubmittedOrChanged,
        ),
      ],
    );
  }
}

/// Labeled dropdown field with crisp Lucide chevron.
class StudioDropdown<T> extends StatelessWidget {
  const StudioDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: c.muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          icon: Icon(LucideIcons.chevronDown, size: 15, color: c.muted),
          dropdownColor: c.panel,
          style: TextStyle(color: c.text, fontSize: 12),
          decoration: const InputDecoration(),
        ),
      ],
    );
  }
}

class StudioToggleEntry {
  const StudioToggleEntry({
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
}

class StudioToggleGrid extends StatelessWidget {
  const StudioToggleGrid({super.key, required this.items});

  final List<StudioToggleEntry> items;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Row(
          children: [
            Expanded(child: _buildTile(c, left)),
            const SizedBox(width: 7),
            Expanded(
              child: right != null
                  ? _buildTile(c, right)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) {
        rows.add(const SizedBox(height: 7));
      }
    }
    return Column(children: rows);
  }

  Widget _buildTile(GeoThemeColors c, StudioToggleEntry entry) {
    return Material(
      color: c.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: entry.value ? c.accent.withValues(alpha: 0.45) : c.border,
        ),
      ),
      child: InkWell(
        onTap: () => entry.onChanged(!entry.value),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            children: [
              if (entry.icon != null) ...[
                Icon(
                  entry.icon,
                  size: 13.5,
                  color: entry.value ? c.accent : c.muted,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Transform.scale(
                scale: 0.76,
                child: Switch.adaptive(
                  value: entry.value,
                  onChanged: entry.onChanged,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StudioSwitchTile extends StatelessWidget {
  const StudioSwitchTile({
    super.key,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Material(
      color: c.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: value ? c.accent.withValues(alpha: 0.4) : c.border,
        ),
      ),
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: value ? c.accentSoft : c.panel2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    size: 15,
                    color: value ? c.accent : c.muted,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: TextStyle(color: c.muted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Switch.adaptive(
                value: value,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
