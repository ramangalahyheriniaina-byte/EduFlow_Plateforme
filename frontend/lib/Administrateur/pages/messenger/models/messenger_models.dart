// Modèles du Messenger (conversations, messages, annuaire pour composer un groupe).

DateTime? _date(dynamic v) {
  if (v == null) return null;
  // Le serveur envoie des dates UTC terminées par « Z » : toLocal() donne l'heure de l'utilisateur.
  return DateTime.tryParse(v.toString())?.toLocal();
}

int _entier(dynamic v, [int defaut = 0]) =>
    v is int ? v : int.tryParse('${v ?? ''}') ?? defaut;

String _texte(dynamic v) => (v ?? '').toString();

List<Map<String, dynamic>> _liste(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

List<String> _textes(dynamic v) =>
    v is List ? v.map((e) => '$e').toList() : <String>[];

// ---------------------------------------------------------------- annuaire
class PersonneAnnuaire {
  final String email;
  final String nom;
  final String role; // prof | etudiant
  final int? idClasse;
  final String? nomClasse;

  const PersonneAnnuaire({
    required this.email,
    required this.nom,
    required this.role,
    this.idClasse,
    this.nomClasse,
  });

  factory PersonneAnnuaire.fromJson(Map<String, dynamic> j) => PersonneAnnuaire(
        email: _texte(j['email']),
        nom: _texte(j['nom']),
        role: _texte(j['role']),
        idClasse: j['id_classe'] == null ? null : _entier(j['id_classe']),
        nomClasse: j['nom_classe']?.toString(),
      );
}

class ClasseAnnuaire {
  final int idClasse;
  final String nomClasse;
  final int nbEtudiants;
  final int nbProfs;
  final int nbSansEmail;

  const ClasseAnnuaire({
    required this.idClasse,
    required this.nomClasse,
    required this.nbEtudiants,
    required this.nbProfs,
    required this.nbSansEmail,
  });

  factory ClasseAnnuaire.fromJson(Map<String, dynamic> j) => ClasseAnnuaire(
        idClasse: _entier(j['id_classe']),
        nomClasse: _texte(j['nom_classe']),
        nbEtudiants: _entier(j['nb_etudiants']),
        nbProfs: _entier(j['nb_profs']),
        nbSansEmail: _entier(j['nb_sans_email']),
      );
}

class Annuaire {
  final List<ClasseAnnuaire> classes;
  final List<PersonneAnnuaire> personnes;
  final int nbProfs;
  final int nbEtudiants;

  /// Vrai pour l'administrateur : « Tous les professeurs / étudiants » est proposé.
  /// Un professeur ne voit que ses classes.
  final bool estGlobal;

  const Annuaire({
    this.classes = const [],
    this.personnes = const [],
    this.nbProfs = 0,
    this.nbEtudiants = 0,
    this.estGlobal = false,
  });

  factory Annuaire.fromJson(Map<String, dynamic> j) => Annuaire(
        classes: _liste(j['classes']).map(ClasseAnnuaire.fromJson).toList(),
        personnes: _liste(j['personnes']).map(PersonneAnnuaire.fromJson).toList(),
        nbProfs: _entier(j['nb_profs']),
        nbEtudiants: _entier(j['nb_etudiants']),
        estGlobal: j['global'] == true,
      );
}

// ---------------------------------------------------------------- sources
/// Règle d'alimentation automatique d'un groupe.
class SourceGroupe {
  static const classeEtudiants = 'classe_etudiants';
  static const classeProfs = 'classe_profs';
  static const tousProfs = 'tous_profs';
  static const tousEtudiants = 'tous_etudiants';

  final String type;
  final int? idClasse;
  final String? libelle;

  const SourceGroupe({required this.type, this.idClasse, this.libelle});

  /// Identité de la règle (une règle n'est présente qu'une fois).
  String get cle => '$type:${idClasse ?? '-'}';

  factory SourceGroupe.fromJson(Map<String, dynamic> j) => SourceGroupe(
        type: _texte(j['type']),
        idClasse: j['id_classe'] == null ? null : _entier(j['id_classe']),
        libelle: j['libelle']?.toString(),
      );

  Map<String, dynamic> toJson() => {'type': type, 'id_classe': idClasse};
}

// ---------------------------------------------------------------- membres
class MembreGroupe {
  final String email;
  final String nom;
  final String role; // admin | prof | etudiant
  final String origine; // createur | manuel | auto
  final bool estAdminGroupe;

  const MembreGroupe({
    required this.email,
    required this.nom,
    required this.role,
    this.origine = 'manuel',
    this.estAdminGroupe = false,
  });

  factory MembreGroupe.fromJson(Map<String, dynamic> j) => MembreGroupe(
        email: _texte(j['email']),
        nom: _texte(j['nom']),
        role: _texte(j['role']),
        origine: _texte(j['origine']),
        estAdminGroupe: j['est_admin_groupe'] == true,
      );
}

/// Membre prévu dans l'aperçu d'un groupe (avant sa création).
class MembreApercu {
  final String email;
  final String nom;
  final String role;
  final List<String> via;

  const MembreApercu({
    required this.email,
    required this.nom,
    required this.role,
    this.via = const [],
  });

  factory MembreApercu.fromJson(Map<String, dynamic> j) => MembreApercu(
        email: _texte(j['email']),
        nom: _texte(j['nom']),
        role: _texte(j['role']),
        via: _textes(j['via']),
      );
}

class ApercuGroupe {
  final List<MembreApercu> membres;
  final int nbSansEmail;

  const ApercuGroupe({this.membres = const [], this.nbSansEmail = 0});

  factory ApercuGroupe.fromJson(Map<String, dynamic> j) => ApercuGroupe(
        membres: _liste(j['membres']).map(MembreApercu.fromJson).toList(),
        nbSansEmail: _entier(j['nb_sans_email']),
      );
}

// ------------------------------------------------------------ conversations
class ApercuMessage {
  final String contenu;
  final String? auteurEmail;
  final String? auteurNom;
  final bool systeme;
  final bool supprime;
  final DateTime? date;

  const ApercuMessage({
    required this.contenu,
    this.auteurEmail,
    this.auteurNom,
    this.systeme = false,
    this.supprime = false,
    this.date,
  });

  factory ApercuMessage.fromJson(Map<String, dynamic> j) => ApercuMessage(
        contenu: _texte(j['contenu']),
        auteurEmail: j['auteur_email']?.toString(),
        auteurNom: j['auteur_nom']?.toString(),
        systeme: j['systeme'] == true,
        supprime: j['supprime'] == true,
        date: _date(j['created_at']),
      );
}

class Conversation {
  final int id;
  final String type; // groupe | direct
  final String nom;
  final String? description;
  final String? emoji;
  final String? couleur; // « #RRGGBB »
  final int nbMembres;
  final int nonLus;
  final ApercuMessage? dernierMessage;
  final DateTime? derniereActivite;
  final bool automatique;
  final String? interlocuteurEmail;
  final String? interlocuteurRole;

  /// Je suis le créateur : je peux gérer le groupe et modérer ses messages.
  final bool estAdminGroupe;

  // Détail (seulement quand on ouvre la conversation)
  final List<MembreGroupe> membres;
  final List<SourceGroupe> sources;
  final List<String> emailsManuels;

  const Conversation({
    required this.id,
    required this.type,
    required this.nom,
    this.description,
    this.emoji,
    this.couleur,
    this.nbMembres = 0,
    this.nonLus = 0,
    this.dernierMessage,
    this.derniereActivite,
    this.automatique = false,
    this.interlocuteurEmail,
    this.interlocuteurRole,
    this.estAdminGroupe = false,
    this.membres = const [],
    this.sources = const [],
    this.emailsManuels = const [],
  });

  bool get estGroupe => type == 'groupe';
  bool get estDirect => type == 'direct';

  factory Conversation.fromJson(Map<String, dynamic> j) {
    final autre = j['interlocuteur'];
    final nom = _texte(j['nom']);
    return Conversation(
      id: _entier(j['id_conversation']),
      type: _texte(j['type']),
      nom: nom.isEmpty ? 'Conversation' : nom,
      description: j['description']?.toString(),
      emoji: j['emoji']?.toString(),
      couleur: j['couleur']?.toString(),
      nbMembres: _entier(j['nb_membres']),
      nonLus: _entier(j['non_lus']),
      dernierMessage: j['dernier_message'] is Map
          ? ApercuMessage.fromJson(Map<String, dynamic>.from(j['dernier_message']))
          : null,
      derniereActivite: _date(j['derniere_activite']),
      automatique: j['automatique'] == true,
      interlocuteurEmail: autre is Map ? autre['email']?.toString() : null,
      interlocuteurRole: autre is Map ? autre['role']?.toString() : null,
      estAdminGroupe: j['est_admin_groupe'] == true,
      membres: _liste(j['membres']).map(MembreGroupe.fromJson).toList(),
      sources: _liste(j['sources']).map(SourceGroupe.fromJson).toList(),
      emailsManuels: _textes(j['emails_manuels']),
    );
  }

  Conversation avecNonLus(int n) => Conversation(
        id: id,
        type: type,
        nom: nom,
        description: description,
        emoji: emoji,
        couleur: couleur,
        nbMembres: nbMembres,
        nonLus: n,
        dernierMessage: dernierMessage,
        derniereActivite: derniereActivite,
        automatique: automatique,
        interlocuteurEmail: interlocuteurEmail,
        interlocuteurRole: interlocuteurRole,
        estAdminGroupe: estAdminGroupe,
        membres: membres,
        sources: sources,
        emailsManuels: emailsManuels,
      );
}

// ----------------------------------------------------------------- messages
class ReactionMessage {
  final String emoji;
  final int nombre;
  final bool moi;
  final List<String> noms;

  const ReactionMessage({
    required this.emoji,
    required this.nombre,
    required this.moi,
    this.noms = const [],
  });

  factory ReactionMessage.fromJson(Map<String, dynamic> j) => ReactionMessage(
        emoji: _texte(j['emoji']),
        nombre: _entier(j['count']),
        moi: j['moi'] == true,
        noms: _textes(j['noms']),
      );
}

class CitationMessage {
  final int id;
  final String? auteurNom;
  final String extrait;
  final bool supprime;

  const CitationMessage({
    required this.id,
    this.auteurNom,
    required this.extrait,
    this.supprime = false,
  });

  factory CitationMessage.fromJson(Map<String, dynamic> j) => CitationMessage(
        id: _entier(j['id_message']),
        auteurNom: j['auteur_nom']?.toString(),
        extrait: _texte(j['extrait']),
        supprime: j['supprime'] == true,
      );
}

class MessageChat {
  final int id;
  final int idConversation;
  final String? auteurEmail;
  final String? auteurNom;
  final String? auteurRole;
  final String contenu;
  final bool systeme;
  final bool modifie;
  final bool supprime;
  final DateTime? date;
  final CitationMessage? reponseA;
  final List<ReactionMessage> reactions;

  const MessageChat({
    required this.id,
    required this.idConversation,
    this.auteurEmail,
    this.auteurNom,
    this.auteurRole,
    required this.contenu,
    this.systeme = false,
    this.modifie = false,
    this.supprime = false,
    this.date,
    this.reponseA,
    this.reactions = const [],
  });

  factory MessageChat.fromJson(Map<String, dynamic> j) => MessageChat(
        id: _entier(j['id_message']),
        idConversation: _entier(j['id_conversation']),
        auteurEmail: j['auteur_email']?.toString(),
        auteurNom: j['auteur_nom']?.toString(),
        auteurRole: j['auteur_role']?.toString(),
        contenu: _texte(j['contenu']),
        systeme: j['systeme'] == true,
        modifie: j['modifie'] == true,
        supprime: j['supprime'] == true,
        date: _date(j['created_at']),
        reponseA: j['reponse_a'] is Map
            ? CitationMessage.fromJson(Map<String, dynamic>.from(j['reponse_a']))
            : null,
        reactions: _liste(j['reactions']).map(ReactionMessage.fromJson).toList(),
      );
}

class PageMessages {
  final List<MessageChat> messages;
  final bool ilEnReste;

  const PageMessages({this.messages = const [], this.ilEnReste = false});
}