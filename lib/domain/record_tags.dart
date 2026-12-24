import 'categories.dart';

enum TagKind { expense, income, label }

/// The owner's settings for one category or label: a name of their own, or a
/// new look for a ready-made category. Records keep only the name.
class RecordTag {
  const RecordTag({
    required this.kind,
    required this.name,
    this.icon = '',
    this.color = '',
    this.hidden = false,
  });

  final TagKind kind;
  final String name;

  /// Keys of the chosen look. Empty means the app picks one from the name.
  final String icon, color;

  /// Left out of the pickers. Records that use it keep it.
  final bool hidden;

  bool get isLabel => kind == TagKind.label;

  /// Category names are shared by income and spending, so the same name never
  /// has two looks. Two devices that add one name get one row.
  String get id => tagId(name, label: isLabel);

  /// A ready-made category. Its name is fixed because the app looks for it.
  bool get readyMade => !isLabel && categoryInfo(name) != null;

  bool get isDefault => readyMade && icon.isEmpty && color.isEmpty && !hidden;

  RecordTag copyWith({
    TagKind? kind,
    String? name,
    String? icon,
    String? color,
    bool? hidden,
  }) => RecordTag(
    kind: kind ?? this.kind,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    hidden: hidden ?? this.hidden,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    if (icon.isNotEmpty) 'icon': icon,
    if (color.isNotEmpty) 'color': color,
    if (hidden) 'hidden': true,
  };

  static RecordTag? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final kind = TagKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    if (name is! String || name.trim().isEmpty || kind == null) return null;
    String text(Object? value) => value is String ? value : '';
    return RecordTag(
      kind: kind,
      name: name.trim(),
      icon: text(json['icon']),
      color: text(json['color']),
      hidden: json['hidden'] == true,
    );
  }
}

String tagKey(String name) => name.trim().toLowerCase();

String tagId(String name, {required bool label}) =>
    '${label ? 'label' : 'category'}:${tagKey(name)}';

/// The longest name the cloud keeps for a category.
const tagNameLimit = 40;

/// The owner's categories and labels, by name.
class RecordTags {
  RecordTags([Iterable<RecordTag> tags = const []])
    : _byId = {
        for (final t in tags)
          if (!t.isDefault) t.id: t,
      };

  final Map<String, RecordTag> _byId;

  Iterable<RecordTag> get all => _byId.values;
  bool get isEmpty => _byId.isEmpty;

  RecordTag? category(String name) => _byId[tagId(name, label: false)];
  RecordTag? label(String name) => _byId[tagId(name, label: true)];

  bool hidesCategory(String name) => category(name)?.hidden ?? false;
  bool hidesLabel(String name) => label(name)?.hidden ?? false;

  /// Names the owner added themselves, in A to Z order.
  List<String> ownNames(TagKind kind) => [
    for (final t in _byId.values)
      if (t.kind == kind && !t.readyMade) t.name,
  ]..sort((a, b) => tagKey(a).compareTo(tagKey(b)));

  RecordTags put(RecordTag tag) => RecordTags([..._byId.values, tag]._latest);

  RecordTags remove(RecordTag tag) => RecordTags([
    for (final t in _byId.values)
      if (t.id != tag.id) t,
  ]);
}

extension on List<RecordTag> {
  /// The last row for each name, so a default look clears an older one.
  Iterable<RecordTag> get _latest => {for (final t in this) t.id: t}.values;
}
