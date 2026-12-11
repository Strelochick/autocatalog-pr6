import '../models/car.dart';
import 'car_photos.dart';
import '../models/manufacturer.dart';

const bodyTypes = <int, String>{
  1: 'Седан',
  2: 'Внедорожник',
  3: 'Кроссовер',
  4: 'Хэтчбек',
  5: 'Купе',
  6: 'Универсал',
  7: 'Пикап',
};

const seedManufacturers = <Manufacturer>[
  Manufacturer(
    id: 1,
    name: 'BMW',
    country: 'Германия',
    foundationYear: 1916,
    description:
        'Баварский производитель автомобилей. Спортивный характер, точная управляемость и современные технологии.',
    logo: 'BMW',
  ),
  Manufacturer(
    id: 2,
    name: 'Mercedes-Benz',
    country: 'Германия',
    foundationYear: 1926,
    description:
        'Производитель легковых и коммерческих автомобилей из Штутгарта. Комфорт и инженерные инновации.',
    logo: 'MB',
  ),
  Manufacturer(
    id: 3,
    name: 'Audi',
    country: 'Германия',
    foundationYear: 1909,
    description:
        'Автомобильная марка из Ингольштадта, известная полным приводом quattro.',
    logo: 'AUDI',
  ),
  Manufacturer(
    id: 4,
    name: 'Toyota',
    country: 'Япония',
    foundationYear: 1937,
    description:
        'Японский автопроизводитель с широким модельным рядом и большим опытом гибридных технологий.',
    logo: 'TOYOTA',
  ),
  Manufacturer(
    id: 5,
    name: 'Volkswagen',
    country: 'Германия',
    foundationYear: 1937,
    description:
        'Немецкий производитель практичных автомобилей для города и путешествий.',
    logo: 'VW',
  ),
  Manufacturer(
    id: 6,
    name: 'Porsche',
    country: 'Германия',
    foundationYear: 1931,
    description:
        'Производитель спортивных автомобилей, сочетающих динамику и повседневную практичность.',
    logo: 'PORSCHE',
  ),
  Manufacturer(
    id: 7,
    name: 'Hyundai',
    country: 'Южная Корея',
    foundationYear: 1967,
    description:
        'Корейский производитель автомобилей, развивающий электрические и гибридные платформы.',
    logo: 'H',
  ),
  Manufacturer(
    id: 8,
    name: 'Kia',
    country: 'Южная Корея',
    foundationYear: 1944,
    description:
        'Корейская марка с выразительным дизайном и широким выбором семейных моделей.',
    logo: 'KIA',
  ),
  Manufacturer(
    id: 9,
    name: 'Honda',
    country: 'Япония',
    foundationYear: 1948,
    description:
        'Японский производитель автомобилей и двигателей с инженерными и спортивными традициями.',
    logo: 'HONDA',
  ),
  Manufacturer(
    id: 10,
    name: 'Nissan',
    country: 'Япония',
    foundationYear: 1933,
    description:
        'Японская автомобильная компания, выпускающая городские автомобили и кроссоверы.',
    logo: 'NISSAN',
  ),
  Manufacturer(
    id: 11,
    name: 'Ford',
    country: 'США',
    foundationYear: 1903,
    description:
        'Американская компания с историей массового автомобилестроения, пикапов и спортивных купе.',
    logo: 'FORD',
  ),
  Manufacturer(
    id: 12,
    name: 'Tesla',
    country: 'США',
    foundationYear: 2003,
    description:
        'Американский производитель электромобилей и систем хранения энергии.',
    logo: 'TESLA',
  ),
];

// Fixed demonstration specifications and prices, not live offers.
final seedCars = <Car>[
  _car(1, 1, '3 Series 320i', 2022, 1, 2.0, 184, 4250000),
  _car(2, 1, 'X5 xDrive40i', 2023, 2, 3.0, 340, 10900000),
  _car(3, 1, 'X3 xDrive20i', 2020, 3, 2.0, 184, 5400000),
  _car(4, 2, 'C 200', 2021, 1, 1.5, 184, 5200000),
  _car(5, 2, 'G 500', 2022, 2, 4.0, 422, 21500000),
  _car(6, 3, 'A4 40 TFSI', 2021, 1, 2.0, 190, 3950000),
  _car(7, 3, 'Q5 45 TFSI', 2023, 3, 2.0, 249, 7900000),
  _car(8, 4, 'Camry 2.5', 2021, 1, 2.5, 200, 3750000),
  _car(9, 4, 'Land Cruiser 300', 2023, 2, 3.5, 415, 13900000),
  _car(10, 4, 'RAV4 2.0', 2022, 3, 2.0, 149, 4150000),
  _car(11, 5, 'Golf 1.4 TSI', 2020, 4, 1.4, 150, 2450000),
  _car(12, 5, 'Passat Variant', 2019, 6, 2.0, 190, 3100000),
  _car(13, 6, '911 Carrera', 2023, 5, 3.0, 385, 17800000),
  _car(14, 6, 'Cayenne', 2022, 3, 3.0, 340, 11900000),
  _car(15, 7, 'Sonata 2.5', 2021, 1, 2.5, 180, 2850000),
  _car(16, 7, 'Tucson 2.0', 2022, 3, 2.0, 150, 3450000),
  _car(17, 8, 'K5 2.5', 2021, 1, 2.5, 194, 2950000),
  _car(18, 8, 'Sportage 2.0', 2020, 3, 2.0, 150, 2650000),
  _car(19, 9, 'Civic 1.5 Turbo', 2022, 4, 1.5, 182, 3300000),
  _car(20, 9, 'CR-V 1.5 Turbo', 2021, 3, 1.5, 190, 3900000),
  _car(21, 10, 'Qashqai 2.0', 2020, 3, 2.0, 144, 2450000),
  _car(22, 11, 'Mustang GT', 2022, 5, 5.0, 450, 7800000),
  _car(23, 11, 'Ranger 2.0', 2021, 7, 2.0, 213, 4350000, diesel: true),
  _car(24, 12, 'Model 3 Long Range', 2023, 1, 0, 498, 5900000, electric: true),
];

Car _car(
  int id,
  int manufacturer,
  String model,
  int year,
  int body,
  double volume,
  int power,
  double price, {
  bool electric = false,
  bool diesel = false,
}) {
  final prefixes = [
    'WBA',
    'WDB',
    'WAU',
    'JTD',
    'WVW',
    'WP0',
    'KMH',
    'KNA',
    'JHM',
    'JN1',
    '1FA',
    '5YJ',
  ];
  return Car(
    id: id,
    brand: seedManufacturers[manufacturer - 1].name,
    model: model,
    year: year,
    vin: '${prefixes[manufacturer - 1]}AA0000${id.toString().padLeft(8, '0')}',
    bodyTypeId: body,
    manufacturerId: manufacturer,
    engine: electric
        ? 'Электрический'
        : diesel
        ? 'Дизельный'
        : 'Бензиновый',
    engineVolume: volume,
    horsepower: power,
    transmission: electric ? 'Редуктор' : 'Автоматическая',
    fuelType: electric
        ? 'Электричество'
        : diesel
        ? 'Дизель'
        : 'Бензин',
    price: price,
    imageUrl: carPhotos[id]?.asset ?? '',
    description:
        '${seedManufacturers[manufacturer - 1].name} $model — ${bodyTypes[body]!.toLowerCase()} $year года. Демонстрационный автомобиль каталога: $power л.с., ${electric ? 'электропривод' : 'двигатель $volume л'}. Стоимость приведена для учебного примера. VIN синтетический и не относится к реальному автомобилю.',
  );
}
