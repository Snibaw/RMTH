/// Modèles de données, rangés par domaine. Les fabriques `fromJson` lisent les lignes
/// renvoyées par Supabase (colonnes en snake_case).
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import '../../core/utils/formatters.dart';
import 'json.dart';
import '../../core/i18n/i18n.dart';

part 'catalog.dart';
part 'page.dart';
part 'people.dart';
part 'social.dart';
part 'config.dart';

/// Identifiant d'un lecteur : l'UUID de son compte Supabase.
typedef UserId = String;
