import '../models/page_result.dart';
import 'catalog_repository.dart';

/// Asynchronous capabilities absent from the synchronous PR3 repository.
abstract interface class CatalogReadSession {
  Future<PageResult<Record>> find(Map<String, dynamic> parameters);
  void cancel();
  void dispose();
}

abstract interface class RemoteCatalogRepository implements CatalogRepository {
  CatalogReadSession openList(String kind);
  Future<Record?> fetch(String kind, int id);
  Future<void> loadReferences();
  Future<Record> overview();
  void close();
}

abstract interface class CancellableRepository {
  void cancelPendingReads();
}

abstract interface class SessionScopedRepository {
  void resetSession();
}
