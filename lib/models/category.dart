import 'json_value.dart';

class Category {
  final int id;
  final String name, description;
  final DateTime? deletedAt;
  const Category({
    required this.id,
    required this.name,
    this.description = '',
    this.deletedAt,
  });
  bool get isDeleted => deletedAt != null;
  Category copyWith({
    int? id,
    String? name,
    String? description,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Category(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory Category.fromJson(Map<String, dynamic> j) => Category(
    id: requiredId(j['id']),
    name: textValue(j['name']),
    description: textValue(j['description']),
    deletedAt: dateValue(j['deletedAt']),
  );
}
