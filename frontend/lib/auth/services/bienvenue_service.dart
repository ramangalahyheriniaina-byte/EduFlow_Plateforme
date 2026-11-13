// Mémorise si la page de bienvenue a déjà été affichée sur cet appareil/navigateur.
//
// La page de bienvenue ne s'affiche qu'à la PREMIÈRE visite : ensuite
// l'application s'ouvre directement sur la page de connexion.
// (Sur le web, la valeur est conservée par le navigateur pour ce site ;
//  « Effacer les données du site » la remet à zéro.)
import 'package:shared_preferences/shared_preferences.dart';

class BienvenueService {
  static const String _cle = 'eduflow_bienvenue_vue';

  /// true si la page de bienvenue a déjà été affichée.
  static Future<bool> dejaVue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_cle) ?? false;
    } catch (e) {
      // En cas de problème de stockage, on préfère afficher la bienvenue
      print('BienvenueService.dejaVue: $e');
      return false;
    }
  }

  /// Enregistre que la page de bienvenue a été affichée.
  static Future<void> marquerCommeVue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cle, true);
    } catch (e) {
      print('BienvenueService.marquerCommeVue: $e');
    }
  }
}