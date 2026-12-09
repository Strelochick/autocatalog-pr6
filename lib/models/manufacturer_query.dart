class ManufacturerQuery {
  final String search, sortField;
  final bool sortAscending, includeDeleted;
  final int page, size;
  final String country;
  final int? yearFrom, yearTo;
  final bool? hasModels;

  const ManufacturerQuery({
    this.country = '',
    this.yearFrom,
    this.yearTo,
    this.hasModels,
    this.search = '',
    this.sortField = 'name',
    this.sortAscending = true,
    this.includeDeleted = false,
    this.page = 1,
    this.size = 10,
  });

  ManufacturerQuery copyWith({
    String? country,
    Object? yearFrom = _unset,
    Object? yearTo = _unset,
    Object? hasModels = _unset,
    String? search,
    String? sortField,
    bool? sortAscending,
    bool? includeDeleted,
    int? page,
    int? size,
  }) => ManufacturerQuery(
    country: country ?? this.country,
    yearFrom: yearFrom == _unset ? this.yearFrom : yearFrom as int?,
    yearTo: yearTo == _unset ? this.yearTo : yearTo as int?,
    hasModels: hasModels == _unset ? this.hasModels : hasModels as bool?,
    search: search ?? this.search,
    sortField: sortField ?? this.sortField,
    sortAscending: sortAscending ?? this.sortAscending,
    includeDeleted: includeDeleted ?? this.includeDeleted,
    page: page ?? 1,
    size: size ?? this.size,
  );
  static const _unset = Object();
  factory ManufacturerQuery.fromUri(Uri uri) {
    final p = uri.queryParameters;
    final sort = (p['sort'] ?? '').split(',');
    final field = ['name', 'country', 'foundationYear'].contains(sort.first)
        ? sort.first
        : 'name';
    final page = int.tryParse(p['page'] ?? '') ?? 1;
    final size = int.tryParse(p['size'] ?? '') ?? 10;
    return ManufacturerQuery(
      country: p['country'] ?? '',
      yearFrom: int.tryParse(p['yearFrom'] ?? ''),
      yearTo: int.tryParse(p['yearTo'] ?? ''),
      hasModels: p['hasModels'] == null ? null : p['hasModels'] == 'true',
      search: p['search'] ?? '',
      sortField: field,
      sortAscending: sort.length < 2 || sort[1] != 'desc',
      includeDeleted: p['includeDeleted'] == 'true',
      page: page > 0 ? page : 1,
      size: [10, 25, 50].contains(size) ? size : 10,
    );
  }
  Uri toUri() => Uri(
    path: '/manufacturers',
    queryParameters: {
      if (country.isNotEmpty) 'country': country,
      if (yearFrom != null) 'yearFrom': '$yearFrom',
      if (yearTo != null) 'yearTo': '$yearTo',
      if (hasModels != null) 'hasModels': '$hasModels',
      if (search.isNotEmpty) 'search': search,

      'sort': '$sortField,${sortAscending ? 'asc' : 'desc'}',
      'page': '$page',
      'size': '$size',
      if (includeDeleted) 'includeDeleted': 'true',
    },
  );
}
