import '../models/customer.dart';
import '../models/driver_license.dart';
import 'seed_data.dart';

// Extend the original 24 PR2 cars without changing their fixtures or IDs.
final additionalCars = [
  for (var i = 0; i < 6; i++)
    seedCars[6 + i].copyWith(
      id: 25 + i,
      vin:
          '${seedCars[6 + i].vin.substring(0, 9)}${(25 + i).toString().padLeft(8, '0')}',
      mileage: 12000 + i * 5000,
      color: 'Синий',
    ),
];

final demoCustomers = [
  Customer(
    id: 1,
    firstName: 'Алексей',
    lastName: 'Примеров',
    email: 'demo@example.test',
    phone: '+7 900 000-00-01',
    birthDate: DateTime(1995, 3, 14),
  ),
  for (final (index, name) in [
    ('Анна', 'Тестова'),
    ('Иван', 'Образцов'),
    ('Мария', 'Макетова'),
    ('Олег', 'Учебнов'),
    ('Елена', 'Демонова'),
    ('Павел', 'Вымышленов'),
    ('Ирина', 'Шаблонова'),
    ('Денис', 'Примеров'),
    ('Ольга', 'Тестова'),
    ('Михаил', 'Образцов'),
    ('Нина', 'Макетова'),
  ].indexed)
    Customer(
      id: index + 2,
      firstName: name.$1,
      lastName: name.$2,
      email: 'demo${index + 2}@example.test',
      phone: '+7 900 000-00-${(index + 2).toString().padLeft(2, '0')}',
      birthDate: DateTime(1980 + index * 2, 5, 10),
      address: 'Вымышленный город, Учебная улица, ${index + 1}',
      driverLicense: index < 5
          ? DriverLicense(
              id: index + 2,
              customerId: index + 2,
              number: 'DEMO-${(index + 2).toString().padLeft(6, '0')}',
              issueDate: DateTime(2018, 1, 10),
              expiryDate: DateTime(index.isEven ? 2030 : 2023, 1, 10),
              categories: index.isEven ? ['B'] : ['B', 'C'],
            )
          : null,
    ),
];
