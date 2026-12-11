class CarPhotoInfo {
  final String asset, label, author, license, licenseUrl, source;
  const CarPhotoInfo({
    required this.asset,
    required this.label,
    required this.author,
    required this.license,
    required this.licenseUrl,
    required this.source,
  });
}

const carPhotos = <int, CarPhotoInfo>{
  1: CarPhotoInfo(
    asset: 'assets/cars/bmw-320i.jpg',
    label: 'BMW 320i M Sport (G20)',
    author: 'Tokumeigakarinoaoshima',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
    source:
        'https://commons.wikimedia.org/wiki/File:BMW_320i_M_Sport_(G20)_front.jpg',
  ),
  7: CarPhotoInfo(
    asset: 'assets/cars/audi-q5.jpg',
    label: '2023 Audi Q5 quattro',
    author: 'LuvsMG481',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
    source:
        'https://commons.wikimedia.org/wiki/File:2023_Audi_Q5_quattro_front.jpg',
  ),
  22: CarPhotoInfo(
    asset: 'assets/cars/ford-mustang.jpg',
    label: '2022 Ford Mustang GT',
    author: 'Calreyn88',
    license: 'CC0 1.0',
    licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
    source: 'https://commons.wikimedia.org/wiki/File:2022_Ford_Mustang.jpg',
  ),
};
