import 'json_value.dart';

class Manufacturer {
  final String website;
  final int id;
  final String name;
  final String country;
  final int foundationYear;
  final String description;
  final String logo;

  final DateTime? deletedAt;
  const Manufacturer({
    this.website = '',
    required this.id,
    required this.name,
    required this.country,
    required this.foundationYear,
    required this.description,
    required this.logo,
    this.deletedAt,
  });
  bool get isDeleted => deletedAt != null;
  Manufacturer copyWith({
    String? website,
    int? id,
    String? name,
    String? country,
    int? foundationYear,
    String? description,
    String? logo,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Manufacturer(
    website: website ?? this.website,
    id: id ?? this.id,
    name: name ?? this.name,
    country: country ?? this.country,
    foundationYear: foundationYear ?? this.foundationYear,
    description: description ?? this.description,
    logo: logo ?? this.logo,

    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'country': country,
    'foundationYear': foundationYear,
    'website': website,
    'logo': logo,
    'description': description,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory Manufacturer.fromJson(Map<String, dynamic> j) => Manufacturer(
    id: requiredId(j['id']),
    name: textValue(j['name']),
    country: textValue(j['country']),
    foundationYear: intValue(j['foundationYear']),
    website: textValue(j['website']),
    logo: textValue(j['logo']),
    description: textValue(j['description']),
    deletedAt: dateValue(j['deletedAt']),
  );
}
