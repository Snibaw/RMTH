typedef Json = Map<String, dynamic>;

int asInt(Object? value, [int fallback = -1]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

String asString(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString();
  return text.isEmpty ? fallback : text;
}

DateTime? asDate(Object? value) => value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

List<Json> asJsonList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}
