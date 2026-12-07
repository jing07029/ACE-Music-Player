enum LibrarySortField {
  folderAndTitle('默认排序'),
  title('按歌名'),
  artist('按歌手'),
  album('按专辑'),
  duration('按时长'),
  lastModified('按时间');

  const LibrarySortField(this.displayName);
  final String displayName;
  String get storageKey => name;
  static LibrarySortField fromStorageKey(String? key) => values.firstWhere(
    (field) => field.storageKey == key,
    orElse: () => folderAndTitle,
  );
}

class LibrarySortConfig {
  const LibrarySortConfig({
    this.field = LibrarySortField.folderAndTitle,
    this.ascending = true,
  });
  static const defaults = LibrarySortConfig();
  final LibrarySortField field;
  final bool ascending;
  LibrarySortConfig copyWith({LibrarySortField? field, bool? ascending}) =>
      LibrarySortConfig(
        field: field ?? this.field,
        ascending: ascending ?? this.ascending,
      );
  Map<String, dynamic> toJson() => {
    'field': field.storageKey,
    'ascending': ascending,
  };
  factory LibrarySortConfig.fromJson(Map<String, dynamic> json) =>
      LibrarySortConfig(
        field: LibrarySortField.fromStorageKey(
          json['field'] is String ? json['field'] as String : null,
        ),
        ascending: json['ascending'] is bool ? json['ascending'] as bool : true,
      );
  @override
  bool operator ==(Object other) =>
      other is LibrarySortConfig &&
      other.field == field &&
      other.ascending == ascending;
  @override
  int get hashCode => Object.hash(field, ascending);
}
