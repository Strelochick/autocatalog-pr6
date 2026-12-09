export '../core/api_exceptions.dart' show ValidationException;

typedef Record = Map<String, dynamic>;
const entityKinds = [
  'cars',
  'manufacturers',
  'models',
  'categories',
  'customers',
];

abstract interface class CatalogRepository {
  String? get notice;
  List<Record> all(String kind);
  Record? byId(String kind, int id);
  Map<String, String> validate(String kind, Record data);
  Future<Record> save(String kind, Record data);
  Future<void> delete(String kind, int id, {bool permanently = false});
  Future<void> restore(String kind, int id);
  Future<int> deleteMany(String kind, Iterable<int> ids);
}
