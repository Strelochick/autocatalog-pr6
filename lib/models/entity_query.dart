class EntityQuery {
  final String kind, search, sortField;
  final bool ascending, includeDeleted;
  final int page, size;
  final Map<String, String> filters;
  const EntityQuery({
    required this.kind,
    this.search = '',
    this.sortField = 'name',
    this.ascending = true,
    this.includeDeleted = false,
    this.page = 1,
    this.size = 10,
    this.filters = const {},
  });
  factory EntityQuery.fromUri(String kind, Uri uri) {
    final p = uri.queryParameters,
        sort = (uri.queryParameters['sort'] ?? 'name,asc').split(',');
    final page = int.tryParse(p['page'] ?? '') ?? 1,
        size = int.tryParse(p['size'] ?? '') ?? 10;
    final allowed = kind == 'customers'
        ? ['name', 'email', 'birthDate']
        : kind == 'models'
        ? ['name', 'productionStartYear']
        : ['name'];
    return EntityQuery(
      kind: kind,
      search: p['search'] ?? '',
      sortField: allowed.contains(sort.first) ? sort.first : 'name',
      ascending: sort.length < 2 || sort[1] != 'desc',
      includeDeleted: p['includeDeleted'] == 'true',
      page: page > 0 ? page : 1,
      size: [10, 25, 50].contains(size) ? size : 10,
      filters: {
        for (final k in [
          'manufacturerId',
          'categoryId',
          'yearFrom',
          'yearTo',
          'hasModels',
          'license',
          'age',
        ])
          if (p[k] != null) k: p[k]!,
      },
    );
  }
  EntityQuery copyWith({
    String? search,
    String? sortField,
    bool? ascending,
    bool? includeDeleted,
    int? page,
    int? size,
    Map<String, String>? filters,
  }) => EntityQuery(
    kind: kind,
    search: search ?? this.search,
    sortField: sortField ?? this.sortField,
    ascending: ascending ?? this.ascending,
    includeDeleted: includeDeleted ?? this.includeDeleted,
    page: page ?? 1,
    size: size ?? this.size,
    filters: filters ?? this.filters,
  );
  Uri toUri() => Uri(
    path: '/$kind',
    queryParameters: {
      'sort': '$sortField,${ascending ? 'asc' : 'desc'}',
      'page': '$page',
      'size': '$size',
      if (search.isNotEmpty) 'search': search,
      if (includeDeleted) 'includeDeleted': 'true',
      ...filters,
    },
  );
}
