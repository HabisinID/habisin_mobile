class ModerationParser {
  const ModerationParser._();

  static List<Map<String, dynamic>> parseList(dynamic response) {
    final dynamic data = response is List
        ? response
        : response is Map
        ? response['results']
        : null;

    if (data is! List) {
      throw const FormatException('Format daftar data moderasi tidak valid.');
    }

    return data.map((item) {
      if (item is! Map) {
        throw const FormatException('Format item moderasi tidak valid.');
      }

      return Map<String, dynamic>.from(item);
    }).toList();
  }
}
