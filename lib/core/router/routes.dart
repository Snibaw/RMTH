/// Tous les chemins de l'app au même endroit : renommer un écran ne casse plus de lien.
/// Les liens externes `rmth://app/<chemin>` (invitation, notification) suivent ces mêmes chemins.
abstract final class Routes {
  static const home = '/accueil';
  static const families = '/familles';
  static const welcome = '/bienvenue';
  static const settings = '/reglages';
  static const reports = '/signalements';
  static const about = '/a-propos';
  static const trash = '/corbeille';
  static const readerCard = '/carte';
  static const scanner = '/scanner';
  static const familyActivity = '/familles/activite';

  /// Mode démo → vrai compte (Google ou e-mail), sans rien perdre.
  static const createAccount = '/creer-mon-compte';

  /// Lien du QR code d'une carte de lecteur : choisir la famille où inviter ce lecteur.
  static String inviteReader(String code) => '/lecteur/$code';

  static String familyBook(int familyId) => '/livre/$familyId';
  static String printBook(int familyId) => '/imprimer/$familyId';
  static String write(int questionId) => '/ecrire/$questionId';
  static String familyInTab(int familyId) => '/familles/famille/$familyId';
}
