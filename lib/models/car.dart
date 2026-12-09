import 'json_value.dart';

class Car {
  final int? modelId;
  final int mileage;
  final String color;
  final int id;
  final String brand;
  final String model;
  final int year;
  final String vin;
  final int bodyTypeId;
  final int manufacturerId;
  final String engine;
  final double engineVolume;
  final int horsepower;
  final String transmission;
  final String fuelType;
  final double price;
  final String imageUrl;
  final String description;

  final DateTime? deletedAt;
  const Car({
    this.modelId,
    this.mileage = 0,
    this.color = '',
    required this.id,
    required this.brand,
    required this.model,
    required this.year,
    required this.vin,
    required this.bodyTypeId,
    required this.manufacturerId,
    required this.engine,
    required this.engineVolume,
    required this.horsepower,
    required this.transmission,
    required this.fuelType,
    required this.price,
    required this.imageUrl,
    required this.description,
    this.deletedAt,
  });
  bool get isDeleted => deletedAt != null;
  Car copyWith({
    int? modelId,
    int? mileage,
    String? color,
    int? id,
    String? brand,
    String? model,
    int? year,
    String? vin,
    int? bodyTypeId,
    int? manufacturerId,
    String? engine,
    double? engineVolume,
    int? horsepower,
    String? transmission,
    String? fuelType,
    double? price,
    String? imageUrl,
    String? description,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Car(
    modelId: modelId ?? this.modelId,
    mileage: mileage ?? this.mileage,
    color: color ?? this.color,
    id: id ?? this.id,
    brand: brand ?? this.brand,
    model: model ?? this.model,
    year: year ?? this.year,
    vin: vin ?? this.vin,
    bodyTypeId: bodyTypeId ?? this.bodyTypeId,
    manufacturerId: manufacturerId ?? this.manufacturerId,
    engine: engine ?? this.engine,
    engineVolume: engineVolume ?? this.engineVolume,
    horsepower: horsepower ?? this.horsepower,
    transmission: transmission ?? this.transmission,
    fuelType: fuelType ?? this.fuelType,
    price: price ?? this.price,
    imageUrl: imageUrl ?? this.imageUrl,
    description: description ?? this.description,

    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'brand': brand,
    'model': model,
    'modelId': modelId,
    'manufacturerId': manufacturerId,
    'year': year,
    'vin': vin,
    'bodyTypeId': bodyTypeId,
    'engine': engine,
    'engineVolume': engineVolume,
    'horsepower': horsepower,
    'transmission': transmission,
    'fuelType': fuelType,
    'mileage': mileage,
    'color': color,
    'price': price,
    'imageUrl': imageUrl,
    'description': description,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory Car.fromJson(Map<String, dynamic> j) => Car(
    id: requiredId(j['id']),
    manufacturerId: requiredId(j['manufacturerId']),
    modelId: j['modelId'] == null ? null : requiredId(j['modelId']),
    brand: textValue(j['brand']),
    model: textValue(j['model']),
    year: intValue(j['year']),
    vin: textValue(j['vin']),
    bodyTypeId: intValue(j['bodyTypeId']),
    engine: textValue(j['engine']),
    engineVolume: doubleValue(j['engineVolume']),
    horsepower: intValue(j['horsepower']),
    transmission: textValue(j['transmission']),
    fuelType: textValue(j['fuelType']),
    mileage: intValue(j['mileage']),
    color: textValue(j['color']),
    price: doubleValue(j['price']),
    imageUrl: textValue(j['imageUrl']),
    description: textValue(j['description']),
    deletedAt: dateValue(j['deletedAt']),
  );
}
