/// Tous les chemins de l'app au même endroit : renommer un écran ne casse plus de lien.
/// Les liens externes `rmth://app/<chemin>` (invitation, notification) suivent ces mêmes chemins.
abstract final class Routes {
  static const home = '/accueil';
  static const families = '/familles';
  static const welcome = '/bienvenue';
  static const settings = '/reglages';
  static const reports = '/signalements';
  static const soundBench = '/sons';
  static const about = '/a-propos';
  static const trash = '/corbeille';
  static const readerCard = '/carte';
  static const scanner = '/scanner';
  static const familyActivity = '/familles/activite';

  static String join(String code) => '/rejoindre/$code';
  static String familyBook(int familyId) => '/livre/$familyId';
  static String write(int questionId) => '/ecrire/$questionId';
  static String familyInTab(int familyId) => '/familles/famille/$familyId';
}
