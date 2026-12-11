class CarQuery {
  final String search, sortField;
  final bool sortAscending, includeDeleted;
  final int page, size;
  final int? bodyTypeId;
  final int? manufacturerId;
  final int? yearFrom;
  final int? yearTo;
  final int? modelId;
  final double? priceFrom, priceTo;
  const CarQuery({
    this.modelId,
    this.priceFrom,
    this.priceTo,
    this.search = '',
    this.sortField = 'brand',
    this.sortAscending = true,
    this.includeDeleted = false,
    this.page = 1,
    this.size = 10,
    this.bodyTypeId,
    this.manufacturerId,
    this.yearFrom,
    this.yearTo,
  });
  static const _unset = Object();
  CarQuery copyWith({
    Object? modelId = _unset,
    Object? priceFrom = _unset,
    Object? priceTo = _unset,
    String? search,
    String? sortField,
    bool? sortAscending,
    bool? includeDeleted,
    int? page,
    int? size,
    Object? bodyTypeId = _unset,
    Object? manufacturerId = _unset,
    Object? yearFrom = _unset,
    Object? yearTo = _unset,
  }) => CarQuery(
    modelId: modelId == _unset ? this.modelId : modelId as int?,
    priceFrom: priceFrom == _unset ? this.priceFrom : priceFrom as double?,
    priceTo: priceTo == _unset ? this.priceTo : priceTo as double?,
    search: search ?? this.search,
    sortField: sortField ?? this.sortField,
    sortAscending: sortAscending ?? this.sortAscending,
    includeDeleted: includeDeleted ?? this.includeDeleted,
    page: page ?? 1,
    size: size ?? this.size,
    bodyTypeId: bodyTypeId == _unset ? this.bodyTypeId : bodyTypeId as int?,
    manufacturerId: manufacturerId == _unset
        ? this.manufacturerId
        : manufacturerId as int?,
    yearFrom: yearFrom == _unset ? this.yearFrom : yearFrom as int?,
    yearTo: yearTo == _unset ? this.yearTo : yearTo as int?,
  );
  factory CarQuery.fromUri(Uri uri) {
    final p = uri.queryParameters;
    final sort = (p['sort'] ?? '').split(',');
    final field =
        ['brand', 'model', 'year', 'price', 'horsepower'].contains(sort.first)
        ? sort.first
        : 'brand';
    final page = int.tryParse(p['page'] ?? '') ?? 1;
    final size = int.tryParse(p['size'] ?? '') ?? 10;
    return CarQuery(
      modelId: int.tryParse(p['modelId'] ?? ''),
      priceFrom: double.tryParse(p['priceFrom'] ?? ''),
      priceTo: double.tryParse(p['priceTo'] ?? ''),
      search: p['search'] ?? '',
      sortField: field,
      sortAscending: sort.length < 2 || sort[1] != 'desc',
      includeDeleted: p['includeDeleted'] == 'true',
      page: page > 0 ? page : 1,
      size: [10, 25, 50].contains(size) ? size : 10,
      bodyTypeId: int.tryParse(p['bodyTypeId'] ?? ''),
      manufacturerId: int.tryParse(p['manufacturerId'] ?? ''),
      yearFrom: int.tryParse(p['yearFrom'] ?? ''),
      yearTo: int.tryParse(p['yearTo'] ?? ''),
    );
  }
  Uri toUri() => Uri(
    path: '/cars',
    queryParameters: {
      if (modelId != null) 'modelId': '$modelId',
      if (priceFrom != null) 'priceFrom': '$priceFrom',
      if (priceTo != null) 'priceTo': '$priceTo',
      if (search.isNotEmpty) 'search': search,
      if (bodyTypeId != null) 'bodyTypeId': '$bodyTypeId',
      if (manufacturerId != null) 'manufacturerId': '$manufacturerId',
      if (yearFrom != null) 'yearFrom': '$yearFrom',
      if (yearTo != null) 'yearTo': '$yearTo',

      'sort': '$sortField,${sortAscending ? 'asc' : 'desc'}',
      'page': '$page',
      'size': '$size',
      if (includeDeleted) 'includeDeleted': 'true',
    },
  );
}
