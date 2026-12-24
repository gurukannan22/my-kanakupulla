import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'page_tint.dart';
import '../theme.dart';

/// Compact category pills for bottom-sheet pickers: quiet tint until chosen,
/// then solid ink. Anchored in the bottom thumb zone for one-handed filtering.
class PickerCategoryChips extends StatelessWidget {
  const PickerCategoryChips({
    super.key,
    required this.sections,
    required this.selected,
    required this.onSelected,
  });

  final List<String> sections;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: K.s4),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(width: K.s2),
        itemBuilder: (context, i) {
          final section = sections[i];
          final on = section == selected;
          return Semantics(
            button: true,
            selected: on,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (!on) HapticFeedback.selectionClick();
                onSelected(section);
              },
              child: Center(
                child: AnimatedContainer(
                  duration: still
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: K.s3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? context.tint : K.soft,
                    borderRadius: BorderRadius.circular(K.rPill),
                  ),
                  child: Text(
                    section,
                    style: K.small.copyWith(
                      fontSize: 13,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: on ? K.onTint : K.text,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Bottom-anchored search input with a one-tap clear button.
class PickerSearchField extends StatefulWidget {
  const PickerSearchField({
    super.key,
    this.hintText,
    this.labelText,
    this.maxLength,
    required this.onChanged,
  });

  final String? hintText;
  final String? labelText;
  final int? maxLength;
  final ValueChanged<String> onChanged;

  @override
  State<PickerSearchField> createState() => _PickerSearchFieldState();
}

class _PickerSearchFieldState extends State<PickerSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autofocus: false,
      maxLength: widget.maxLength,
      decoration: InputDecoration(
        counterText: widget.maxLength == null ? null : '',
        hintText: widget.hintText,
        labelText: widget.labelText,
        // Without a label above it, the text belongs in the middle.
        contentPadding: widget.labelText == null
            ? const EdgeInsets.symmetric(vertical: 15)
            : null,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: _clear,
              ),
      ),
      onChanged: (value) {
        setState(() {});
        widget.onChanged(value);
      },
    );
  }
}

/// Bottom thumb-zone dock holding category chips above the search bar.
class PickerBottomDock extends StatelessWidget {
  const PickerBottomDock({super.key, this.chips, this.searchField});

  final Widget? chips;
  final Widget? searchField;

  @override
  Widget build(BuildContext context) {
    if (chips == null && searchField == null) {
      return const SafeArea(top: false, child: SizedBox.shrink());
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: K.surface,
        border: Border(top: BorderSide(color: K.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            top: chips != null ? K.s1 : K.s2,
            bottom: K.s3,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?chips,
              if (searchField != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    K.s4,
                    chips != null ? K.s1 : 0,
                    K.s4,
                    0,
                  ),
                  child: searchField!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Responsive modal sheet shell that keeps scrollable options on top and
/// thumb-reachable search/category controls anchored at the bottom above the
/// keyboard and navigation bar.
class PickerSheetScaffold extends StatelessWidget {
  const PickerSheetScaffold({
    super.key,
    this.title,
    this.heightFactor = 0.85,
    this.expand = true,
    required this.body,
    this.bottomDock,
  });

  final Widget? title;
  final double heightFactor;
  final bool expand;
  final Widget body;
  final Widget? bottomDock;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final targetMax = MediaQuery.sizeOf(context).height * heightFactor;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.maxHeight.isFinite
              ? math.min(targetMax, constraints.maxHeight)
              : targetMax;
          final content = Column(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?title,
              if (expand) Expanded(child: body) else Flexible(child: body),
              bottomDock ??
                  const SafeArea(top: false, child: SizedBox.shrink()),
            ],
          );
          return expand
              ? SizedBox(height: maxHeight, child: content)
              : ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: content,
                );
        },
      ),
    );
  }
}
