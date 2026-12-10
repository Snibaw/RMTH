part of '../rmth_api.dart';

/// Livre de famille à imprimer : la mise en page choisie par la famille (une ligne par famille).
mixin _BookApi on _ApiCore {
  Future<Map<String, dynamic>> getFamilyBook(int familyId) => _read(
        'family_book_$familyId',
        () => _db.from('family_books').select('layout').eq('family_id', familyId).maybeSingle(),
        (json) => json is Map && json['layout'] is Map ? Map<String, dynamic>.from(json['layout'] as Map) : <String, dynamic>{},
      );

  Future<void> saveFamilyBook(int familyId, Map<String, dynamic> layout) async {
    await _guard(() => _db.from('family_books').upsert({
          'family_id': familyId,
          'layout': layout,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
          'updated_by': myId,
        }));
    await _cache?.setString('cache_family_book_$familyId', jsonEncode({'layout': layout}));
  }

  /// Octets d'un fichier du livre (photo), pour le PDF.
  Future<Uint8List?> fileBytes(String path) async {
    try {
      return await _guard(() => _db.storage.from(RmthApi.mediaBucket).download(path), silent: true);
    } catch (e) {
      AppLog.warn('Photo non chargée pour le PDF', e);
      return null;
    }
  }
}
