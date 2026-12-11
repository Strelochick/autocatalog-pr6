import 'json_value.dart';
import 'driver_license.dart';

class Customer {
  final int id;
  final String firstName, lastName, patronymic, email, phone, address;
  final DateTime? birthDate, deletedAt;
  final DriverLicense? driverLicense;
  const Customer({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.patronymic = '',
    this.address = '',
    this.birthDate,
    this.deletedAt,
    this.driverLicense,
  });
  String get fullName => '$lastName $firstName $patronymic'.trim();
  bool get isDeleted => deletedAt != null;
  Customer copyWith({
    int? id,
    String? firstName,
    String? lastName,
    String? patronymic,
    String? email,
    String? phone,
    String? address,
    DateTime? birthDate,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DriverLicense? driverLicense,
    bool clearDriverLicense = false,
  }) => Customer(
    id: id ?? this.id,
    firstName: firstName ?? this.firstName,
    lastName: lastName ?? this.lastName,
    patronymic: patronymic ?? this.patronymic,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    address: address ?? this.address,
    birthDate: birthDate ?? this.birthDate,
    deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
    driverLicense: clearDriverLicense
        ? null
        : driverLicense ?? this.driverLicense,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'firstName': firstName,
    'lastName': lastName,
    'patronymic': patronymic,
    'email': email,
    'phone': phone,
    'address': address,
    'birthDate': birthDate?.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'driverLicense': driverLicense?.toJson(),
  };
  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
    id: requiredId(j['id']),
    firstName: textValue(j['firstName']),
    lastName: textValue(j['lastName']),
    patronymic: textValue(j['patronymic']),
    email: textValue(j['email']),
    phone: textValue(j['phone']),
    address: textValue(j['address']),
    birthDate: dateValue(j['birthDate']),
    deletedAt: dateValue(j['deletedAt']),
    driverLicense: j['driverLicense'] is Map
        ? DriverLicense.fromJson(
            Map<String, dynamic>.from(j['driverLicense'] as Map),
          )
        : null,
  );
}
