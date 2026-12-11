import 'json_value.dart';

class DriverLicense {
  final int id, customerId;
  final String number;
  final DateTime? issueDate, expiryDate;
  final List<String> categories;
  const DriverLicense({
    required this.id,
    required this.customerId,
    required this.number,
    this.issueDate,
    this.expiryDate,
    this.categories = const [],
  });
  bool get isExpired =>
      expiryDate != null && expiryDate!.isBefore(DateTime.now());
  DriverLicense copyWith({
    int? id,
    int? customerId,
    String? number,
    DateTime? issueDate,
    DateTime? expiryDate,
    List<String>? categories,
  }) => DriverLicense(
    id: id ?? this.id,
    customerId: customerId ?? this.customerId,
    number: number ?? this.number,
    issueDate: issueDate ?? this.issueDate,
    expiryDate: expiryDate ?? this.expiryDate,
    categories: List.unmodifiable(categories ?? this.categories),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'customerId': customerId,
    'number': number,
    'issueDate': issueDate?.toIso8601String(),
    'expiryDate': expiryDate?.toIso8601String(),
    'categories': categories,
  };
  factory DriverLicense.fromJson(Map<String, dynamic> j) => DriverLicense(
    id: requiredId(j['id']),
    customerId: requiredId(j['customerId']),
    number: textValue(j['number']),
    issueDate: dateValue(j['issueDate']),
    expiryDate: dateValue(j['expiryDate']),
    categories: stringList(j['categories']),
  );
}
