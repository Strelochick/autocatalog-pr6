import 'json_value.dart';

class CarModel {
  final int id, manufacturerId, productionStartYear;
  final int? productionEndYear;
  final String name, description;
  final List<int> categoryIds;
  final DateTime? deletedAt;
  const CarModel({
    required this.id,
    required this.manufacturerId,
    required this.name,
    required this.productionStartYear,
    this.productionEndYear,
    this.categoryIds = const [],
    this.description = '',
    this.deletedAt,
  });
  bool get isDeleted => deletedAt != null;
  CarModel copyWith({
    int? id,
    int? manufacturerId,
    String? name,
    int? productionStartYear,
    int? productionEndYear,
    bool clearProductionEndYear = false,
    List<int>? categoryIds,
    String? description,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => CarModel(
    id: id ?? this.id,
    manufacturerId: manufacturerId ?? this.manufacturerId,
    name: name ?? this.name,
    productionStartYear: productionStartYear ?? this.productionStartYear,
    productionEndYear: clearProductionEndYear
        ? null
        : productionEndYear ?? this.productionEndYear,
    categoryIds: List.unmodifiable(categoryIds ?? this.categoryIds),
    description: description ?? this.description,
    deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'manufacturerId': manufacturerId,
    'name': name,
    'productionStartYear': productionStartYear,
    'productionEndYear': productionEndYear,
    'categoryIds': categoryIds,
    'description': description,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory CarModel.fromJson(Map<String, dynamic> j) => CarModel(
    id: requiredId(j['id']),
    manufacturerId: requiredId(j['manufacturerId']),
    name: textValue(j['name']),
    productionStartYear: intValue(j['productionStartYear']),
    productionEndYear: j['productionEndYear'] == null
        ? null
        : intValue(j['productionEndYear']),
    categoryIds: idList(j['categoryIds']),
    description: textValue(j['description']),
    deletedAt: dateValue(j['deletedAt']),
  );
}
