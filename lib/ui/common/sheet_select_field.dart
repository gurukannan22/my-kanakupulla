import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'page_tint.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'picker_bottom_bar.dart';
import 'press_scale.dart';

/// An option shown inside [SheetSelectField] and its bottom sheet.
class SheetSelectOption<T> {
  const SheetSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.leading,
    this.child,
    this.searchText,
    this.category,
  });

  final T value;
  final String label;
  final String? subtitle;
  final Widget? leading;
  final Widget? child;
  final String? searchText;
  final String? category;

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    if (label.toLowerCase().contains(normalized)) return true;
    if (subtitle != null && subtitle!.toLowerCase().contains(normalized)) {
      return true;
    }
    if (searchText != null && searchText!.toLowerCase().contains(normalized)) {
      return true;
    }
    return false;
  }
}

/// One-handed select control that opens choices in a bottom sheet rather than
/// a floating popup menu near the top of the screen.
class SheetSelectField<T> extends FormField<T> {
  SheetSelectField({
    super.key,
    required T? value,
    required this.options,
    required this.onChanged,
    this.labelText,
    this.sheetTitle,
    this.hintText,
    this.helperText,
    this.disabledHint,
    this.prefixIcon,
    this.searchable,
    this.searchHintText,
    this.plain = false,
    this.plainStyle,
    this.plainHintStyle,
    super.enabled = true,
    super.validator,
    super.autovalidateMode,
  }) : super(
         initialValue: value,
         builder: (state) => (state as _SheetSelectFieldState<T>)._buildField(),
       );

  final List<SheetSelectOption<T>> options;
  final ValueChanged<T?>? onChanged;
  final String? labelText;
  final String? sheetTitle;
  final String? hintText;
  final String? helperText;
  final Widget? disabledHint;
  final Widget? prefixIcon;
  final bool? searchable;
  final String? searchHintText;
  final bool plain;
  final TextStyle? plainStyle;
  final TextStyle? plainHintStyle;

  @override
  FormFieldState<T> createState() => _SheetSelectFieldState<T>();
}

class _SheetSelectFieldState<T> extends FormFieldState<T> {
  bool _focused = false;

  SheetSelectField<T> get _widget => widget as SheetSelectField<T>;

  @override
  void didUpdateWidget(covariant FormField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldField = oldWidget as SheetSelectField<T>;
    if (oldField.initialValue != _widget.initialValue) {
      setValue(_widget.initialValue);
    }
  }

  SheetSelectOption<T>? get _selectedOption {
    for (final option in _widget.options) {
      if (option.value == value) return option;
    }
    return null;
  }

  bool get _interactive => _widget.enabled && _widget.onChanged != null;

  Future<void> _openSheet() async {
    if (!_interactive || _widget.options.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showOptionsSheet<T>(
      context,
      title: _widget.sheetTitle ?? _widget.labelText ?? 'Choose an option',
      options: _widget.options,
      selected: _selectedOption,
      searchable: _widget.searchable,
      searchHintText: _widget.searchHintText,
    );
    if (!mounted || picked == null) return;
    HapticFeedback.selectionClick();
    didChange(picked.value);
    _widget.onChanged?.call(picked.value);
  }

  Widget _buildDisplayContent(BuildContext context) {
    final selected = _selectedOption;
    if (!_interactive && selected == null && _widget.disabledHint != null) {
      return DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: Theme.of(context).disabledColor),
        child: _widget.disabledHint!,
      );
    }
    if (selected != null) {
      if (selected.child != null) {
        return DefaultTextStyle.merge(
          style: Theme.of(context).textTheme.bodyLarge,
          child: selected.child!,
        );
      }
      final baseStyle = _widget.plain
          ? (_widget.plainStyle ?? K.body.copyWith(fontSize: 17, color: K.text))
          : Theme.of(context).textTheme.bodyLarge;
      final style = _interactive
          ? baseStyle
          : baseStyle?.copyWith(color: Theme.of(context).disabledColor);
      if (selected.leading != null && _widget.prefixIcon == null) {
        return Row(
          children: [
            selected.leading!,
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                selected.label,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      }
      return Text(
        selected.label,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    final hint = _widget.hintText ?? '';
    return Text(
      hint,
      style: _widget.plain
          ? (_widget.plainHintStyle ??
                K.body.copyWith(fontSize: 17, color: K.faint))
          : Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: Theme.of(context).hintColor),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildField() {
    final content = _buildDisplayContent(context);
    final selected = _selectedOption;
    final semanticLabel = _widget.labelText ?? _widget.sheetTitle ?? 'Select';
    final semanticValue = selected?.label ?? _widget.hintText ?? '';

    if (_widget.plain) {
      return Semantics(
        button: true,
        enabled: _interactive,
        label: semanticLabel,
        value: semanticValue,
        onTap: _interactive ? _openSheet : null,
        child: ExcludeSemantics(
          child: PressInk(
            borderRadius: BorderRadius.circular(K.rSm),
            onFocusChange: (focused) {
              if (mounted) setState(() => _focused = focused);
            },
            onTap: _interactive ? _openSheet : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: content),
                  const SizedBox(width: K.s2),
                  Icon(
                    Icons.expand_more_rounded,
                    color: _interactive ? K.muted : K.faint,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      enabled: _interactive,
      label: semanticLabel,
      value: semanticValue,
      onTap: _interactive ? _openSheet : null,
      child: ExcludeSemantics(
        child: PressInk(
          borderRadius: BorderRadius.circular(K.rSm),
          onFocusChange: (focused) {
            if (mounted) setState(() => _focused = focused);
          },
          onTap: _interactive ? _openSheet : null,
          child: InputDecorator(
            isFocused: _focused,
            isEmpty: _selectedOption == null && _widget.hintText == null,
            decoration: InputDecoration(
              labelText: _widget.labelText,
              helperText: _widget.helperText,
              helperMaxLines: 4,
              errorText: errorText,
              errorMaxLines: 2,
              prefixIcon: _widget.prefixIcon,
              suffixIcon: Icon(
                Icons.expand_more_rounded,
                color: _interactive ? K.muted : K.faint,
              ),
            ),
            child: (_selectedOption == null && _widget.hintText == null)
                ? const SizedBox(height: 24)
                : content,
          ),
        ),
      ),
    );
  }
}

/// The list of choices on its own, for a row that is not a form field.
Future<SheetSelectOption<T>?> showOptionsSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetSelectOption<T>> options,
  SheetSelectOption<T>? selected,
  bool? searchable,
  String? searchHintText,
}) => showModalBottomSheet<SheetSelectOption<T>>(
  context: context,
  sheetAnimationStyle: sheetStyleOf(context),
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _SelectOptionsSheet<T>(
    title: title,
    options: options,
    selected: selected,
    searchable: searchable ?? options.length >= 8,
    searchHintText: searchHintText ?? 'Search options',
  ),
);

class _SelectOptionsSheet<T> extends StatefulWidget {
  const _SelectOptionsSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.searchable,
    required this.searchHintText,
  });

  final String title;
  final List<SheetSelectOption<T>> options;
  final SheetSelectOption<T>? selected;
  final bool searchable;
  final String searchHintText;

  @override
  State<_SelectOptionsSheet<T>> createState() => _SelectOptionsSheetState<T>();
}

class _SelectOptionsSheetState<T> extends State<_SelectOptionsSheet<T>> {
  static const _allCategories = 'All';
  String _query = '';
  String _category = _allCategories;

  @override
  Widget build(BuildContext context) {
    final categories = [
      _allCategories,
      ...{
        for (final option in widget.options)
          if (option.category != null && option.category!.trim().isNotEmpty)
            option.category!.trim(),
      },
    ];
    final hasChips = categories.length > 2;
    final chosen = categories.contains(_category) ? _category : _allCategories;
    final filtered = widget.options.where((o) {
      if (hasChips &&
          chosen != _allCategories &&
          o.category?.trim() != chosen) {
        return false;
      }
      return _query.trim().isEmpty || o.matches(_query);
    }).toList();
    final hasDock = widget.searchable || hasChips;
    final list = filtered.isEmpty
        ? Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(K.s5, K.s4, K.s5, K.s6),
              child: Text(
                'No matching options.',
                style: K.body,
                textAlign: TextAlign.center,
              ),
            ),
          )
        : ListView.separated(
            shrinkWrap: !hasDock,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              K.s3,
              K.s1,
              K.s3,
              hasDock ? K.s3 : K.s5,
            ),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: K.s1),
            itemBuilder: (context, index) {
              final option = filtered[index];
              final isSelected =
                  widget.selected != null &&
                  option.value == widget.selected!.value;
              return Material(
                color: isSelected
                    ? context.tintInk.withValues(alpha: .10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(K.rMd),
                child: PressInk(
                  borderRadius: BorderRadius.circular(K.rMd),
                  onTap: () => Navigator.pop(context, option),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: K.s3,
                        vertical: K.s3,
                      ),
                      child: Row(
                        children: [
                          if (option.leading != null &&
                              option.child == null) ...[
                            option.leading!,
                            const SizedBox(width: K.s3),
                          ],
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                option.child ??
                                    Text(
                                      option.label,
                                      style: isSelected
                                          ? K.bodyStrong.copyWith(
                                              color: context.tintInk,
                                              fontSize: 15,
                                            )
                                          : K.bodyStrong.copyWith(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                    ),
                                if (option.subtitle != null) ...[
                                  const SizedBox(height: 2),
                                  Text(option.subtitle!, style: K.small),
                                ],
                              ],
                            ),
                          ),
                          if (isSelected) ...[
                            const SizedBox(width: K.s2),
                            Icon(
                              Icons.check_rounded,
                              size: 20,
                              color: context.tintInk,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
    return PickerSheetScaffold(
      heightFactor: hasDock ? 0.85 : 0.78,
      expand: hasDock,
      title: Padding(
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s3),
        child: Text(widget.title, style: K.h2),
      ),
      body: list,
      bottomDock: hasDock
          ? PickerBottomDock(
              chips: hasChips
                  ? PickerCategoryChips(
                      key: const ValueKey('sheet-select-sections'),
                      sections: categories,
                      selected: chosen,
                      onSelected: (value) => setState(() => _category = value),
                    )
                  : null,
              searchField: widget.searchable
                  ? PickerSearchField(
                      key: const ValueKey('sheet-select-search'),
                      hintText: widget.searchHintText,
                      onChanged: (v) => setState(() => _query = v),
                    )
                  : null,
            )
          : null,
    );
  }
}
