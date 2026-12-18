class BookLine {
  const BookLine({
    required this.lineNo,
    required this.urdu,
    required this.hindi,
  });

  final int lineNo;
  final String urdu;
  final String hindi;

  factory BookLine.fromJson(Map<String, dynamic> json) {
    return BookLine(
      lineNo: (json['line_no'] as num).toInt(),
      urdu: (json['urdu'] as String?) ?? '',
      hindi: (json['hindi'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'line_no': lineNo,
        'urdu': urdu,
        'hindi': hindi,
      };
}

class BookPageModel {
  const BookPageModel({
    required this.id,
    required this.bookId,
    required this.pageNumber,
    required this.lines,
    required this.updatedAt,
    this.pendingSync = false,
  });

  final String id;
  final String bookId;
  final int pageNumber;
  final List<BookLine> lines;
  final DateTime updatedAt;
  final bool pendingSync;
}
