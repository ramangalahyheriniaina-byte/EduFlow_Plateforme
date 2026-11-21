// État du Messenger.
//
// Pas de connexion temps réel à maintenir : la liste des conversations est relue
// toutes les 8 s (tant que l'utilisateur est connecté, ce qui alimente la pastille
// de messages non lus du menu) et la conversation ouverte toutes les 3 s.
// Les requêtes sont légères et passent par le même nginx que le reste de l'appli.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/messenger_models.dart';
import '../services/messenger_service.dart';

class MessengerViewModel extends ChangeNotifier {
  final MessengerService _service = MessengerService();

  static const _delaiListe = Duration(seconds: 8);
  static const _delaiMessages = Duration(seconds: 3);

  String _monEmail = '';
  String _monNom = '';
  bool _actif = false;
  bool _detruit = false;

  // Liste
  List<Conversation> _conversations = [];
  bool _listeChargee = false;
  bool _chargementListe = false;
  String? _erreurListe;
  bool _requeteListe = false;

  // Conversation ouverte
  int? _idOuverte;
  Conversation? _detail;
  List<MessageChat> _messages = [];
  bool _chargementMessages = false;
  bool _chargementPlus = false;
  bool _ilEnReste = false;
  String? _erreurMessages;
  bool _requeteMessages = false;
  final Map<int, int> _dernierLuEnvoye = {};

  // Composeur
  MessageChat? _enReponseA;
  MessageChat? _enEdition;
  bool _envoiEnCours = false;

  // Annuaire (pour composer un groupe)
  Annuaire? _annuaire;
  bool _chargementAnnuaire = false;

  // Photos de profil (clé : email en minuscules)
  final Map<String, String> _photos = {};
  final Set<String> _photosDemandees = {};

  Timer? _timerListe;
  Timer? _timerMessages;

  // ------------------------------------------------------------------ accès
  String get monEmail => _monEmail;
  String get monNom => _monNom;
  List<Conversation> get conversations => _conversations;
  bool get listeChargee => _listeChargee;
  bool get chargementListe => _chargementListe;
  String? get erreurListe => _erreurListe;

  int? get idOuverte => _idOuverte;
  Conversation? get ouverte => _detail;
  List<MessageChat> get messages => _messages;
  bool get chargementMessages => _chargementMessages;
  bool get chargementPlus => _chargementPlus;
  bool get ilEnReste => _ilEnReste;
  String? get erreurMessages => _erreurMessages;

  MessageChat? get enReponseA => _enReponseA;
  MessageChat? get enEdition => _enEdition;
  bool get envoiEnCours => _envoiEnCours;

  Annuaire? get annuaire => _annuaire;
  bool get chargementAnnuaire => _chargementAnnuaire;

  int get totalNonLus => _conversations.fold<int>(0, (somme, c) => somme + c.nonLus);

  bool estMoi(String? email) => email != null && email.toLowerCase() == _monEmail;

  String? photoDe(String? email) => email == null ? null : _photos[email.toLowerCase()];

  // -------------------------------------------------------------- démarrage
  /// Démarre le rafraîchissement automatique (appelé à l'arrivée sur l'appli).
  void demarrer({required String email, required String nom}) {
    final nouvelEmail = email.trim().toLowerCase();
    if (_actif && nouvelEmail == _monEmail) return;
    if (_actif) arreter();

    _monEmail = nouvelEmail;
    _monNom = nom;
    _actif = true;

    chargerListe();
    _timerListe = Timer.periodic(_delaiListe, (_) => chargerListe(silencieux: true));
  }

  /// Arrête tout et efface l'état (déconnexion).
  void arreter() {
    _timerListe?.cancel();
    _timerMessages?.cancel();
    _timerListe = null;
    _timerMessages = null;
    _actif = false;

    _conversations = [];
    _listeChargee = false;
    _chargementListe = false;
    _erreurListe = null;
    _idOuverte = null;
    _detail = null;
    _messages = [];
    _ilEnReste = false;
    _erreurMessages = null;
    _enReponseA = null;
    _enEdition = null;
    _annuaire = null;
    _photos.clear();
    _photosDemandees.clear();
    _dernierLuEnvoye.clear();
    _monEmail = '';
    _notifier();
  }

  @override
  void dispose() {
    _detruit = true;
    _timerListe?.cancel();
    _timerMessages?.cancel();
    super.dispose();
  }

  void _notifier() {
    if (!_detruit) notifyListeners();
  }

  // ------------------------------------------------------------------ liste
  Future<void> chargerListe({bool silencieux = false}) async {
    if (_requeteListe || !_actif) return;
    _requeteListe = true;

    if (!silencieux && !_listeChargee) {
      _chargementListe = true;
      _notifier();
    }

    try {
      var liste = await _service.conversations();
      // La conversation que je suis en train de lire n'a pas de « non lus »
      if (_idOuverte != null) {
        liste = liste.map((c) => c.id == _idOuverte ? c.avecNonLus(0) : c).toList();
      }
      _conversations = liste;
      _listeChargee = true;
      _erreurListe = null;
      demanderPhotos(liste.map((c) => c.interlocuteurEmail).whereType<String>());
    } catch (e) {
      if (!silencieux || !_listeChargee) _erreurListe = '$e';
    } finally {
      _requeteListe = false;
      _chargementListe = false;
      _notifier();
    }
  }

  Conversation? _dansLaListe(int id) {
    for (final c in _conversations) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ------------------------------------------------- conversation ouverte
  Future<void> ouvrir(int id) async {
    if (_idOuverte == id) return;

    _timerMessages?.cancel();
    _idOuverte = id;
    _detail = _dansLaListe(id);
    _messages = [];
    _ilEnReste = false;
    _erreurMessages = null;
    _enReponseA = null;
    _enEdition = null;
    _chargementMessages = true;
    _notifier();

    // Détail (membres, sources) en parallèle des messages
    rafraichirDetail();
    await chargerMessages();

    if (_idOuverte == id) {
      _timerMessages = Timer.periodic(_delaiMessages, (_) => chargerMessages(silencieux: true));
    }
  }

  void fermer() {
    _timerMessages?.cancel();
    _timerMessages = null;
    _idOuverte = null;
    _detail = null;
    _messages = [];
    _ilEnReste = false;
    _erreurMessages = null;
    _enReponseA = null;
    _enEdition = null;
    _notifier();
  }

  /// Relit le détail (membres à jour, car un groupe par classe évolue tout seul).
  Future<void> rafraichirDetail() async {
    final id = _idOuverte;
    if (id == null) return;
    try {
      final detail = await _service.detail(id);
      if (_idOuverte != id) return;
      _detail = detail;
      demanderPhotos(detail.membres.map((m) => m.email));
      _notifier();
    } catch (_) {
      // le détail est un confort : on garde ce qu'on a
    }
  }

  Future<void> chargerMessages({bool silencieux = false}) async {
    final id = _idOuverte;
    if (id == null || _requeteMessages) return;
    _requeteMessages = true;

    try {
      final page = await _service.messages(id);
      if (_idOuverte != id) return;
      _fusionner(page);
      _erreurMessages = null;
      demanderPhotos(page.messages.map((m) => m.auteurEmail).whereType<String>());
      _marquerLuSiBesoin(id);
    } catch (e) {
      if (_idOuverte == id && (!silencieux || _messages.isEmpty)) _erreurMessages = '$e';
    } finally {
      _requeteMessages = false;
      _chargementMessages = false;
      _notifier();
    }
  }

  /// La dernière page remplace la fenêtre récente ; les messages plus anciens déjà
  /// chargés (« voir plus ») sont conservés.
  void _fusionner(PageMessages page) {
    if (page.messages.isEmpty) {
      _messages = [];
      _ilEnReste = false;
      return;
    }
    final premier = page.messages.first.id;
    final anciens = _messages.where((m) => m.id < premier).toList();
    _messages = [...anciens, ...page.messages];
    if (anciens.isEmpty) _ilEnReste = page.ilEnReste;
  }

  Future<void> chargerPlus() async {
    final id = _idOuverte;
    if (id == null || _chargementPlus || !_ilEnReste || _messages.isEmpty) return;
    _chargementPlus = true;
    _notifier();

    try {
      final page = await _service.messages(id, avant: _messages.first.id);
      if (_idOuverte == id) {
        _messages = [...page.messages, ..._messages];
        _ilEnReste = page.ilEnReste;
      }
    } catch (e) {
      _erreurMessages = '$e';
    } finally {
      _chargementPlus = false;
      _notifier();
    }
  }

  void _marquerLuSiBesoin(int id) {
    if (_messages.isEmpty) return;
    final dernier = _messages.last.id;
    if (dernier <= (_dernierLuEnvoye[id] ?? 0)) return;
    _dernierLuEnvoye[id] = dernier;

    _conversations = _conversations.map((c) => c.id == id ? c.avecNonLus(0) : c).toList();
    unawaited(_service.marquerLu(id, dernier).catchError((_) {}));
  }

  // ------------------------------------------------------------- composeur
  void repondreA(MessageChat? message) {
    _enReponseA = message;
    if (message != null) _enEdition = null;
    _notifier();
  }

  void editer(MessageChat? message) {
    _enEdition = message;
    if (message != null) _enReponseA = null;
    _notifier();
  }

  /// Envoie (ou enregistre la modification). Retourne un message d'erreur, ou null si tout va bien.
  Future<String?> envoyer(String texte) async {
    final id = _idOuverte;
    final contenu = texte.trim();
    if (id == null || contenu.isEmpty) return null;

    _envoiEnCours = true;
    _notifier();

    try {
      if (_enEdition != null) {
        final maj = await _service.modifierMessage(_enEdition!.id, contenu);
        _remplacerMessage(maj);
        _enEdition = null;
      } else {
        final msg = await _service.envoyer(id, contenu, reponseAId: _enReponseA?.id);
        if (_idOuverte == id && !_messages.any((m) => m.id == msg.id)) {
          _messages = [..._messages, msg];
        }
        _enReponseA = null;
        _dernierLuEnvoye[id] = msg.id;
        // le serveur trie la liste par dernière activité
        unawaited(chargerListe(silencieux: true));
      }
      return null;
    } catch (e) {
      return '$e';
    } finally {
      _envoiEnCours = false;
      _notifier();
    }
  }

  void _remplacerMessage(MessageChat maj) {
    final index = _messages.indexWhere((m) => m.id == maj.id);
    if (index == -1) return;
    final copie = [..._messages];
    copie[index] = maj;
    _messages = copie;
  }

  Future<String?> reagir(MessageChat message, String? emoji) async {
    try {
      final maj = await _service.reagir(message.id, emoji);
      _remplacerMessage(maj);
      _notifier();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<String?> supprimerMessage(MessageChat message) async {
    try {
      await _service.supprimerMessage(message.id);
      if (_enReponseA?.id == message.id) _enReponseA = null;
      if (_enEdition?.id == message.id) _enEdition = null;
      await chargerMessages(silencieux: true);
      unawaited(chargerListe(silencieux: true));
      return null;
    } catch (e) {
      return '$e';
    }
  }

  // ------------------------------------------------- création / gestion
  Future<void> chargerAnnuaire({bool force = false}) async {
    if (_chargementAnnuaire) return;
    if (_annuaire != null && !force) return;
    _chargementAnnuaire = true;
    _notifier();
    try {
      _annuaire = await _service.annuaire();
    } finally {
      _chargementAnnuaire = false;
      _notifier();
    }
  }

  /// Qui serait dans le groupe ? (lève une MessengerException en cas d'erreur)
  Future<ApercuGroupe> apercu(List<SourceGroupe> sources, Iterable<String> emails) =>
      _service.apercu(sources, emails);

  Future<Conversation> creerGroupe({
    required String nom,
    String? description,
    String? emoji,
    String? couleur,
    required List<SourceGroupe> sources,
    required List<String> emails,
  }) async {
    final conv = await _service.creerGroupe(
      nom: nom,
      description: description,
      emoji: emoji,
      couleur: couleur,
      sources: sources,
      emails: emails,
    );
    await chargerListe(silencieux: true);
    await ouvrir(conv.id);
    return conv;
  }

  Future<Conversation> ouvrirDirect(String email) async {
    final conv = await _service.ouvrirDirect(email);
    await chargerListe(silencieux: true);
    await ouvrir(conv.id);
    return conv;
  }

  Future<void> modifierInfos(
    int id, {
    required String nom,
    String? description,
    String? emoji,
    String? couleur,
  }) async {
    final conv = await _service.modifierInfos(
      id,
      nom: nom,
      description: description,
      emoji: emoji,
      couleur: couleur,
    );
    if (_idOuverte == id) _detail = conv;
    await chargerListe(silencieux: true);
    _notifier();
  }

  Future<void> modifierComposition(
    int id, {
    required List<SourceGroupe> sources,
    required List<String> emails,
  }) async {
    final conv = await _service.modifierComposition(id, sources: sources, emails: emails);
    if (_idOuverte == id) {
      _detail = conv;
      demanderPhotos(conv.membres.map((m) => m.email));
    }
    await chargerListe(silencieux: true);
    await chargerMessages(silencieux: true);
    _notifier();
  }

  Future<void> supprimerConversation(int id) async {
    await _service.supprimerConversation(id);
    if (_idOuverte == id) fermer();
    await chargerListe(silencieux: true);
  }

  // ----------------------------------------------------------------- photos
  /// Demande (une seule fois par personne) les photos de profil manquantes.
  void demanderPhotos(Iterable<String> emails) {
    final nouveaux = emails
        .map((e) => e.toLowerCase())
        .where((e) => e.isNotEmpty && !_photosDemandees.contains(e))
        .toSet();
    if (nouveaux.isEmpty) return;
    _photosDemandees.addAll(nouveaux);
    unawaited(_chargerPhotos(nouveaux.toList()));
  }

  Future<void> _chargerPhotos(List<String> emails) async {
    for (var i = 0; i < emails.length; i += 100) {
      try {
        final lot = await _service.photos(emails.skip(i).take(100));
        if (lot.isNotEmpty) {
          _photos.addAll(lot);
          _notifier();
        }
      } catch (_) {
        // pas de photo : l'interface affiche les initiales
      }
    }
  }
}
