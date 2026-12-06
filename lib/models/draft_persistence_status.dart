/// A storage result describes the repository that actually completed the
/// operation. A local save never implies a server save or synchronization.
enum DraftPersistenceStatus {
  savedLocally,
  savedToServer,
  serverSaveFailed,
  serverUnavailable,
}
