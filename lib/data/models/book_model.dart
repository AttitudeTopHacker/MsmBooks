enum BookStatus {
  draft('draft'),
  published('published');

  const BookStatus(this.value);
  final String value;

  static BookStatus fromString(String raw) {
    return raw == 'published' ? BookStatus.published : BookStatus.draft;
  }
}

class BookModel {
  const BookModel({
    required this.id,
    required this.ownerId,
    this.ownerName,
    required this.titleHindi,
    this.titleUrdu,
    required this.status,
    required this.totalPages,
    required this.createdAt,
    required this.updatedAt,
    this.cachedPagesCount = 0,
    this.lastReadPage = 0,
    this.pendingSync = false,
  });

  final String id;
  final String ownerId;
  final String? ownerName;
  final String? titleUrdu;
  final String titleHindi;
  final BookStatus status;
  final int totalPages;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int cachedPagesCount;
  final int lastReadPage;
  final bool pendingSync;

  bool get isPublished => status == BookStatus.published;
  bool get isOfflineSynced =>
      totalPages == 0 || cachedPagesCount >= totalPages;
}
