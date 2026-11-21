// Appels à l'API du Messenger (FastAPI : /api/v1/messenger).
//
// On n'utilise pas ApiService.put/delete ici : les réponses « 204 sans contenu »
// y sont mal typées. Cette petite couche lit le jeton et le serveur depuis
// ApiService, puis gère elle-même les erreurs (message du serveur conservé).
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/services/api_service.dart';
import '../models/messenger_models.dart';

class MessengerException implements Exception {
  final String message;
  const MessengerException(this.message);

  @override
  String toString() => message;
}

class MessengerService {
  static const _base = '/messenger';

  Uri _uri(String chemin, [Map<String, String>? requete]) {
    final uri = Uri.parse('${ApiService.baseUrl}${ApiService.apiVersion}$_base$chemin');
    return requete == null ? uri : uri.replace(queryParameters: requete);
  }

  Map<String, String> _entetes() {
    final token = ApiService().token;
    if (token == null || token.isEmpty) {
      throw const MessengerException('Session expirée : reconnectez-vous.');
    }
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  /// Exécute la requête, retourne le JSON décodé (null si corps vide).
  Future<dynamic> _appel(
    String methode,
    String chemin, {
    Map<String, dynamic>? corps,
    Map<String, String>? requete,
  }) async {
    final uri = _uri(chemin, requete);
    final entetes = _entetes();
    final texte = corps == null ? null : jsonEncode(corps);

    http.Response reponse;
    try {
      switch (methode) {
        case 'POST':
          reponse = await http.post(uri, headers: entetes, body: texte);
          break;
        case 'PUT':
          reponse = await http.put(uri, headers: entetes, body: texte);
          break;
        case 'PATCH':
          reponse = await http.patch(uri, headers: entetes, body: texte);
          break;
        case 'DELETE':
          reponse = await http.delete(uri, headers: entetes);
          break;
        default:
          reponse = await http.get(uri, headers: entetes);
      }
    } catch (_) {
      throw const MessengerException('Impossible de joindre le serveur. Vérifiez votre connexion.');
    }

    dynamic data;
    if (reponse.body.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(reponse.bodyBytes));
      } catch (_) {
        data = null;
      }
    }

    if (reponse.statusCode >= 200 && reponse.statusCode < 300) return data;

    if (reponse.statusCode == 401) {
      throw const MessengerException('Session expirée : reconnectez-vous.');
    }
    throw MessengerException(_messageErreur(data, reponse.statusCode));
  }

  String _messageErreur(dynamic data, int code) {
    if (data is Map && data['detail'] != null) {
      final detail = data['detail'];
      if (detail is List) {
        return detail.map((e) {
          final msg = e is Map ? (e['msg'] ?? e).toString() : e.toString();
          // Pydantic préfixe « Value error, » : inutile pour l'utilisateur
          return msg.replaceFirst('Value error, ', '');
        }).join('\n');
      }
      return detail.toString();
    }
    return 'Erreur serveur ($code)';
  }

  List<Map<String, dynamic>> _liste(dynamic v) => v is List
      ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  // ------------------------------------------------------------ annuaire
  Future<Annuaire> annuaire() async {
    final data = await _appel('GET', '/annuaire');
    return Annuaire.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<ApercuGroupe> apercu(List<SourceGroupe> sources, Iterable<String> emails) async {
    final data = await _appel('POST', '/apercu', corps: {
      'sources': sources.map((s) => s.toJson()).toList(),
      'emails': emails.toList(),
    });
    return ApercuGroupe.fromJson(Map<String, dynamic>.from(data as Map));
  }

  // ------------------------------------------------------- conversations
  Future<List<Conversation>> conversations() async {
    final data = await _appel('GET', '/conversations');
    return _liste(data).map(Conversation.fromJson).toList();
  }

  Future<Conversation> detail(int id) async {
    final data = await _appel('GET', '/conversations/$id');
    return Conversation.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Conversation> creerGroupe({
    required String nom,
    String? description,
    String? emoji,
    String? couleur,
    required List<SourceGroupe> sources,
    required List<String> emails,
  }) async {
    final data = await _appel('POST', '/conversations', corps: {
      'type': 'groupe',
      'nom': nom,
      'description': description,
      'emoji': emoji,
      'couleur': couleur,
      'sources': sources.map((s) => s.toJson()).toList(),
      'emails': emails,
    });
    return Conversation.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Conversation> ouvrirDirect(String email) async {
    final data = await _appel('POST', '/conversations', corps: {
      'type': 'direct',
      'emails': [email],
    });
    return Conversation.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Conversation> modifierInfos(
    int id, {
    required String nom,
    String? description,
    String? emoji,
    String? couleur,
  }) async {
    final data = await _appel('PATCH', '/conversations/$id', corps: {
      'nom': nom,
      'description': description,
      'emoji': emoji,
      'couleur': couleur,
    });
    return Conversation.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Conversation> modifierComposition(
    int id, {
    required List<SourceGroupe> sources,
    required List<String> emails,
  }) async {
    final data = await _appel('PUT', '/conversations/$id/composition', corps: {
      'sources': sources.map((s) => s.toJson()).toList(),
      'emails': emails,
    });
    return Conversation.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> supprimerConversation(int id) async {
    await _appel('DELETE', '/conversations/$id');
  }

  // ------------------------------------------------------------- messages
  Future<PageMessages> messages(int idConversation, {int limite = 50, int? avant}) async {
    final data = await _appel('GET', '/conversations/$idConversation/messages', requete: {
      'limite': '$limite',
      if (avant != null) 'avant': '$avant',
    });
    final map = Map<String, dynamic>.from(data as Map);
    return PageMessages(
      messages: _liste(map['messages']).map(MessageChat.fromJson).toList(),
      ilEnReste: map['il_en_reste'] == true,
    );
  }

  Future<MessageChat> envoyer(int idConversation, String contenu, {int? reponseAId}) async {
    final data = await _appel('POST', '/conversations/$idConversation/messages', corps: {
      'contenu': contenu,
      'reponse_a_id': reponseAId,
    });
    return MessageChat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<MessageChat> modifierMessage(int idMessage, String contenu) async {
    final data = await _appel('PATCH', '/messages/$idMessage', corps: {'contenu': contenu});
    return MessageChat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> supprimerMessage(int idMessage) async {
    await _appel('DELETE', '/messages/$idMessage');
  }

  Future<MessageChat> reagir(int idMessage, String? emoji) async {
    final data = await _appel('PUT', '/messages/$idMessage/reaction', corps: {'emoji': emoji});
    return MessageChat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> marquerLu(int idConversation, int jusquaId) async {
    await _appel('POST', '/conversations/$idConversation/lu', corps: {'jusqua_id': jusquaId});
  }

  // --------------------------------------------------------------- photos
  Future<Map<String, String>> photos(Iterable<String> emails) async {
    final liste = emails.where((e) => e.isNotEmpty).toSet().toList();
    if (liste.isEmpty) return {};
    final data = await _appel('GET', '/photos', requete: {'emails': liste.join(',')});
    final photos = data is Map ? data['photos'] : null;
    if (photos is! Map) return {};
    return photos.map((k, v) => MapEntry('$k'.toLowerCase(), '$v'));
  }
}
