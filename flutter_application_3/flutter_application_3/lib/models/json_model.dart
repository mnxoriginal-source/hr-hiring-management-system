/// Base class for read-only API models: typed getters over the decoded JSON map.
/// Keeps models small while giving screens compile-time-checked field access.
abstract class JsonModel {
  const JsonModel(this.raw);
  final Map<String, dynamic> raw;

  String s(String k) => raw[k]?.toString() ?? '';
  String? sn(String k) {
    final v = raw[k];
    if (v == null) return null;
    final t = v.toString();
    return t.isEmpty ? null : t;
  }

  int i(String k) => (raw[k] as num?)?.toInt() ?? 0;
  int? inN(String k) => (raw[k] as num?)?.toInt();
  double d(String k) => (raw[k] as num?)?.toDouble() ?? 0;
  double? dn(String k) => (raw[k] as num?)?.toDouble();
  bool b(String k) => raw[k] == true;
  DateTime? dt(String k) => raw[k] == null ? null : DateTime.tryParse(raw[k].toString())?.toLocal();
  DateTime dtReq(String k) => dt(k) ?? DateTime.fromMillisecondsSinceEpoch(0);
  List<String> strs(String k) => (raw[k] as List?)?.map((e) => e.toString()).toList() ?? const [];
  Map<String, dynamic>? obj(String k) => raw[k] is Map ? Map<String, dynamic>.from(raw[k] as Map) : null;
  List<T> list<T>(String k, T Function(Map<String, dynamic>) f) =>
      (raw[k] as List?)?.whereType<Map>().map((e) => f(Map<String, dynamic>.from(e))).toList() ?? <T>[];
}

class Paged<T> {
  Paged({required this.items, required this.page, required this.pageSize, required this.totalCount});

  final List<T> items;
  final int page;
  final int pageSize;
  final int totalCount;

  int get totalPages => pageSize == 0 ? 0 : (totalCount / pageSize).ceil();
  bool get hasMore => page < totalPages;

  static Paged<T> fromJson<T>(Map<String, dynamic> json, T Function(Map<String, dynamic>) f) => Paged(
        items: (json['items'] as List? ?? const []).whereType<Map>().map((e) => f(Map<String, dynamic>.from(e))).toList(),
        page: (json['page'] as num?)?.toInt() ?? 1,
        pageSize: (json['pageSize'] as num?)?.toInt() ?? 20,
        totalCount: (json['totalCount'] as num?)?.toInt() ?? 0,
      );
}
