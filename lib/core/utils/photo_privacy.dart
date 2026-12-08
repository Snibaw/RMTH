import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Retire d'une photo tout ce qui n'est pas l'image elle-même avant de l'envoyer :
/// coordonnées GPS (souvent le domicile), date, modèle du téléphone…
///
/// Le module photo d'Android recopie ces métadonnées (EXIF) dans la photo réduite : sans ce
/// nettoyage, la famille pourrait savoir où chaque photo a été prise.
/// L'orientation est d'abord appliquée aux pixels, pour que la photo reste à l'endroit.
Future<Uint8List> stripPhotoMetadata(Uint8List bytes, {int quality = 85}) =>
    compute(_strip, (bytes, quality));

Uint8List _strip((Uint8List, int) input) {
  final (bytes, quality) = input;
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded != null) {
      final upright = img.bakeOrientation(decoded);
      upright.exif = img.ExifData();
      upright.iccProfile = null;
      return Uint8List.fromList(img.encodeJpg(upright, quality: quality));
    }
  } catch (_) {
    // Photo illisible par le décodeur : on retire au moins les blocs de métadonnées ci-dessous.
  }
  return _dropJpegMetadataSegments(bytes);
}

/// Repli : enlève les segments APP1 à APP15 (EXIF, XMP…) d'un JPEG sans le décoder.
Uint8List _dropJpegMetadataSegments(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return bytes;
  final out = BytesBuilder(copy: false)..add([0xFF, 0xD8]);
  var i = 2;
  while (i + 4 <= bytes.length && bytes[i] == 0xFF) {
    final marker = bytes[i + 1];
    if (marker == 0xDA) break; // début de l'image : le reste est copié tel quel
    final length = (bytes[i + 2] << 8) | bytes[i + 3];
    final end = i + 2 + length;
    if (end > bytes.length) break;
    final isMetadata = marker >= 0xE1 && marker <= 0xEF;
    if (!isMetadata) out.add(bytes.sublist(i, end));
    i = end;
  }
  out.add(bytes.sublist(i));
  return out.toBytes();
}
