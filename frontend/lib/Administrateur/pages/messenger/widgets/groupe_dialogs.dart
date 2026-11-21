// Création d'un groupe (ou modification de ses membres) et message direct.
//
// Principe : l'administrateur ne choisit pas les gens un par un, il choisit des
// CLASSES (« Étudiants de L2 Info », « Professeurs de L2 Info », « Tous les
// professeurs »...). Un aperçu en direct, calculé par le serveur, montre qui sera
// dans le groupe. Le groupe reste ensuite à jour tout seul quand la classe change.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/messenger_models.dart';
import '../view_model/messenger_view_model.dart';
import 'messenger_avatars.dart';
import 'messenger_style.dart';

// ======================================================================
// Petits sélecteurs réutilisables
// ======================================================================
class SelecteurCouleur extends StatelessWidget {
  final String valeur;
  final ValueChanged<String> onChange;

  const SelecteurCouleur({super.key, required this.valeur, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final hex in MsgStyle.couleursGroupe)
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onChange(hex),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: MsgStyle.depuisHex(hex),
                shape: BoxShape.circle,
                border: Border.all(
                  color: valeur.toLowerCase() == hex.toLowerCase()
                      ? MsgStyle.texte
                      : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: valeur.toLowerCase() == hex.toLowerCase()
                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                  : null,
            ),
          ),
      ],
    );
  }
}

class SelecteurEmoji extends StatelessWidget {
  final String valeur;
  final ValueChanged<String> onChange;

  const SelecteurEmoji({super.key, required this.valeur, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in MsgStyle.emojisGroupe)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onChange(e),
            child: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: valeur == e ? MsgStyle.bleuPale : MsgStyle.fond,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: valeur == e ? MsgStyle.bleuClair : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Text(e, style: const TextStyle(fontSize: 21)),
            ),
          ),
      ],
    );
  }
}

InputDecoration _champ(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: MsgStyle.fond,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: MsgStyle.bleuClair, width: 1.6),
      ),
    );

// ======================================================================
// Créer un groupe / modifier ses membres
// ======================================================================
class GroupeDialog extends StatefulWidget {
  /// null : création. Sinon : modification de la composition de ce groupe.
  final Conversation? existant;

  const GroupeDialog({super.key, this.existant});

  @override
  State<GroupeDialog> createState() => _GroupeDialogState();
}

class _GroupeDialogState extends State<GroupeDialog> {
  final Map<String, SourceGroupe> _sources = {};
  final Set<String> _emails = {};

  final TextEditingController _recherche = TextEditingController();
  final TextEditingController _nom = TextEditingController();
  final TextEditingController _description = TextEditingController();

  int _etape = 0; // 0 : membres, 1 : infos du groupe
  int _onglet = 0; // 0 : par classe, 1 : personnes
  String _emoji = '🎓';
  String _couleur = MsgStyle.couleursGroupe.first;

  ApercuGroupe? _apercu;
  bool _chargementApercu = false;
  String? _erreurApercu;
  String? _erreur;
  bool _envoi = false;
  Timer? _delai;
  int _versionApercu = 0;

  bool get _edition => widget.existant != null;

  @override
  void initState() {
    super.initState();
    final existant = widget.existant;
    if (existant != null) {
      for (final s in existant.sources) {
        _sources[s.cle] = s;
      }
      _emails.addAll(existant.emailsManuels);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final vm = context.read<MessengerViewModel>();
      try {
        await vm.chargerAnnuaire(force: true);
      } catch (e) {
        if (mounted) setState(() => _erreur = '$e');
      }
      if (mounted) _planifierApercu();
    });
  }

  @override
  void dispose() {
    _delai?.cancel();
    _recherche.dispose();
    _nom.dispose();
    _description.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------------- aperçu
  void _planifierApercu() {
    _delai?.cancel();
    if (_sources.isEmpty && _emails.isEmpty) {
      setState(() {
        _apercu = null;
        _erreurApercu = null;
        _chargementApercu = false;
      });
      return;
    }

    setState(() => _chargementApercu = true);
    final version = ++_versionApercu;
    _delai = Timer(const Duration(milliseconds: 250), () async {
      try {
        final apercu = await context
            .read<MessengerViewModel>()
            .apercu(_sources.values.toList(), _emails.toList());
        if (!mounted || version != _versionApercu) return;
        context.read<MessengerViewModel>().demanderPhotos(apercu.membres.map((m) => m.email));
        setState(() {
          _apercu = apercu;
          _erreurApercu = null;
          _chargementApercu = false;
        });
      } catch (e) {
        if (!mounted || version != _versionApercu) return;
        setState(() {
          _erreurApercu = '$e';
          _chargementApercu = false;
        });
      }
    });
  }

  void _basculerSource(SourceGroupe source) {
    if (_sources.containsKey(source.cle)) {
      _sources.remove(source.cle);
    } else {
      _sources[source.cle] = source;
    }
    _planifierApercu();
  }

  void _basculerPersonne(String email) {
    if (!_emails.remove(email)) _emails.add(email);
    _planifierApercu();
  }

  String _libelle(SourceGroupe s, Annuaire? annuaire) {
    if (s.libelle != null && s.libelle!.isNotEmpty) return s.libelle!;
    switch (s.type) {
      case SourceGroupe.tousProfs:
        return 'Tous les professeurs';
      case SourceGroupe.tousEtudiants:
        return 'Tous les étudiants';
    }
    String nom = 'classe ${s.idClasse}';
    for (final c in annuaire?.classes ?? const <ClasseAnnuaire>[]) {
      if (c.idClasse == s.idClasse) nom = c.nomClasse;
    }
    return s.type == SourceGroupe.classeProfs ? 'Professeurs · $nom' : 'Étudiants · $nom';
  }

  // ----------------------------------------------------------------- actions
  void _suivant() {
    if (_sources.isEmpty && _emails.isEmpty) {
      setState(() => _erreur = 'Choisissez au moins une classe ou une personne.');
      return;
    }
    if ((_apercu?.membres.isEmpty ?? false)) {
      setState(() => _erreur = 'Personne à ajouter : les classes choisies n’ont aucun membre avec une adresse email.');
      return;
    }
    if (_nom.text.trim().isEmpty && _sources.length == 1) {
      _nom.text = _libelle(_sources.values.first, context.read<MessengerViewModel>().annuaire);
    }
    setState(() {
      _erreur = null;
      _etape = 1;
    });
  }

  Future<void> _valider() async {
    final vm = context.read<MessengerViewModel>();
    setState(() {
      _envoi = true;
      _erreur = null;
    });

    try {
      if (_edition) {
        await vm.modifierComposition(
          widget.existant!.id,
          sources: _sources.values.toList(),
          emails: _emails.toList(),
        );
      } else {
        final nom = _nom.text.trim();
        if (nom.isEmpty) {
          setState(() {
            _envoi = false;
            _erreur = 'Donnez un nom au groupe.';
          });
          return;
        }
        final description = _description.text.trim();
        await vm.creerGroupe(
          nom: nom,
          description: description.isEmpty ? null : description,
          emoji: _emoji,
          couleur: _couleur,
          sources: _sources.values.toList(),
          emails: _emails.toList(),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = '$e';
        });
      }
    }
  }

  // ------------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final taille = MediaQuery.of(context).size;
    final annuaire = context.watch<MessengerViewModel>().annuaire;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(
        horizontal: taille.width < 700 ? 10 : 28,
        vertical: taille.width < 700 ? 16 : 28,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 1000, maxHeight: taille.height < 760 ? taille.height - 32 : 720),
        child: Column(
          children: [
            _entete(),
            const Divider(height: 1, color: MsgStyle.bordure),
            Expanded(
              child: _etape == 0 ? _etapeMembres(annuaire) : _etapeInfos(),
            ),
            const Divider(height: 1, color: MsgStyle.bordure),
            _pied(),
          ],
        ),
      ),
    );
  }

  Widget _entete() {
    final titre = _edition
        ? 'Modifier les membres'
        : (_etape == 0 ? 'Nouveau groupe' : 'Personnalisez le groupe');
    final sousTitre = _edition
        ? 'Les membres venant d’une classe sont mis à jour automatiquement.'
        : (_etape == 0 ? 'Étape 1 sur 2 · Qui doit en faire partie ?' : 'Étape 2 sur 2 · Nom et apparence');

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 12, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(gradient: MsgStyle.degrade, shape: BoxShape.circle),
            child: const Icon(Icons.group_add_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: MsgStyle.texte,
                  ),
                ),
                const SizedBox(height: 2),
                Text(sousTitre, style: const TextStyle(fontSize: 13, color: MsgStyle.gris)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: _envoi ? null : () => Navigator.pop(context, false),
            icon: const Icon(Icons.close_rounded, color: MsgStyle.gris),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- étape 1 : membres
  Widget _etapeMembres(Annuaire? annuaire) {
    if (annuaire == null) {
      return Center(
        child: _erreur != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_erreur!, textAlign: TextAlign.center,
                    style: const TextStyle(color: MsgStyle.danger)),
              )
            : const CircularProgressIndicator(
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation<Color>(MsgStyle.bleuClair),
              ),
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        final large = c.maxWidth >= 760;
        final selection = _selection(annuaire);
        final resume = _resume(annuaire);

        if (large) {
          return Row(
            children: [
              Expanded(flex: 6, child: selection),
              const VerticalDivider(width: 1, color: MsgStyle.bordure),
              Expanded(flex: 5, child: resume),
            ],
          );
        }
        return Column(
          children: [
            Expanded(flex: 5, child: selection),
            const Divider(height: 1, color: MsgStyle.bordure),
            Expanded(flex: 4, child: resume),
          ],
        );
      },
    );
  }

  Widget _selection(Annuaire annuaire) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
          child: Row(
            children: [
              _onglet_('Par classe', Icons.school_rounded, 0),
              const SizedBox(width: 8),
              _onglet_('Personnes', Icons.person_search_rounded, 1),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: TextField(
            controller: _recherche,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _onglet == 0 ? 'Rechercher une classe' : 'Rechercher un nom ou un email',
              hintStyle: const TextStyle(color: MsgStyle.grisClair, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, color: MsgStyle.grisClair, size: 21),
              filled: true,
              fillColor: MsgStyle.fond,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(child: _onglet == 0 ? _listeClasses(annuaire) : _listePersonnes(annuaire)),
      ],
    );
  }

  Widget _onglet_(String texte, IconData icone, int index) {
    final actif = _onglet == index;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() {
        _onglet = index;
        _recherche.clear();
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: actif ? MsgStyle.bleu : MsgStyle.fond,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone, size: 17, color: actif ? Colors.white : MsgStyle.gris),
            const SizedBox(width: 6),
            Text(
              texte,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: actif ? Colors.white : MsgStyle.gris,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listeClasses(Annuaire annuaire) {
    final q = MsgStyle.sansAccents(_recherche.text.trim());
    final classes = annuaire.classes
        .where((c) => q.isEmpty || MsgStyle.sansAccents(c.nomClasse).contains(q))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      children: [
        if (q.isEmpty && annuaire.estGlobal) ...[
          const Text(
            'Tout le monde',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: MsgStyle.grisClair),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PuceSource(
                libelle: 'Tous les professeurs',
                nombre: annuaire.nbProfs,
                icone: Icons.cast_for_education_rounded,
                couleur: MsgStyle.couleurRole('prof'),
                actif: _sources.containsKey('${SourceGroupe.tousProfs}:-'),
                onTap: () => _basculerSource(const SourceGroupe(type: SourceGroupe.tousProfs)),
              ),
              _PuceSource(
                libelle: 'Tous les étudiants',
                nombre: annuaire.nbEtudiants,
                icone: Icons.school_rounded,
                couleur: MsgStyle.couleurRole('etudiant'),
                actif: _sources.containsKey('${SourceGroupe.tousEtudiants}:-'),
                onTap: () => _basculerSource(const SourceGroupe(type: SourceGroupe.tousEtudiants)),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (q.isEmpty) ...[
          Text(
            annuaire.estGlobal ? 'Par classe ou niveau' : 'Mes classes',
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w800, color: MsgStyle.grisClair),
          ),
          const SizedBox(height: 8),
        ],
        if (classes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'Aucune classe disponible',
                style: TextStyle(color: MsgStyle.gris),
              ),
            ),
          ),
        for (final c in classes) _carteClasse(c),
      ],
    );
  }

  Widget _carteClasse(ClasseAnnuaire c) {
    final cleE = '${SourceGroupe.classeEtudiants}:${c.idClasse}';
    final cleP = '${SourceGroupe.classeProfs}:${c.idClasse}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (_sources.containsKey(cleE) || _sources.containsKey(cleP))
              ? MsgStyle.bleuClair
              : MsgStyle.bordure,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.class_rounded, size: 19, color: MsgStyle.bleu),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  c.nomClasse,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: MsgStyle.texte,
                  ),
                ),
              ),
              if (c.nbSansEmail > 0)
                Tooltip(
                  message: '${c.nbSansEmail} personne(s) sans email ne pourront pas être ajoutées',
                  child: const Icon(Icons.warning_amber_rounded, size: 18, color: MsgStyle.orange),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PuceSource(
                libelle: 'Étudiants',
                nombre: c.nbEtudiants,
                icone: Icons.school_rounded,
                couleur: MsgStyle.couleurRole('etudiant'),
                actif: _sources.containsKey(cleE),
                onTap: () => _basculerSource(
                  SourceGroupe(type: SourceGroupe.classeEtudiants, idClasse: c.idClasse),
                ),
              ),
              _PuceSource(
                libelle: 'Professeurs',
                nombre: c.nbProfs,
                icone: Icons.cast_for_education_rounded,
                couleur: MsgStyle.couleurRole('prof'),
                actif: _sources.containsKey(cleP),
                onTap: () => _basculerSource(
                  SourceGroupe(type: SourceGroupe.classeProfs, idClasse: c.idClasse),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _listePersonnes(Annuaire annuaire) {
    final q = MsgStyle.sansAccents(_recherche.text.trim());
    final moi = context.read<MessengerViewModel>().monEmail;
    final resultats = annuaire.personnes.where((p) {
      if (p.email == moi) return false;
      if (q.isEmpty) return true;
      return MsgStyle.sansAccents('${p.nom} ${p.email} ${p.nomClasse ?? ''}').contains(q);
    }).take(60).toList();

    if (resultats.isEmpty) {
      return const Center(
        child: Text('Aucune personne trouvée', style: TextStyle(color: MsgStyle.gris)),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      itemCount: resultats.length,
      itemBuilder: (context, i) {
        final p = resultats[i];
        final choisi = _emails.contains(p.email);
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onTap: () => _basculerPersonne(p.email),
          leading: AvatarPersonneMsg(email: p.email, nom: p.nom, taille: 40),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  p.nom,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
              ),
              const SizedBox(width: 8),
              PastilleRole(role: p.role, compact: true),
            ],
          ),
          subtitle: Text(
            p.nomClasse ?? p.email,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, color: MsgStyle.gris),
          ),
          trailing: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: choisi ? MsgStyle.bleu : Colors.transparent,
              shape: BoxShape.circle,
              border: Border.all(color: choisi ? MsgStyle.bleu : MsgStyle.bordure, width: 2),
            ),
            child: choisi ? const Icon(Icons.check_rounded, color: Colors.white, size: 16) : null,
          ),
        );
      },
    );
  }

  // Résumé : qui sera dans le groupe (calculé par le serveur)
  Widget _resume(Annuaire annuaire) {
    final membres = _apercu?.membres ?? const <MembreApercu>[];

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                const Text(
                  'Membres du groupe',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: MsgStyle.texte),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(
                    color: MsgStyle.bleuPale,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${membres.length}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: MsgStyle.bleu,
                    ),
                  ),
                ),
                const Spacer(),
                if (_chargementApercu)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
          if (_sources.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in _sources.values)
                    InputChip(
                      label: Text(_libelle(s, annuaire), style: const TextStyle(fontSize: 12.5)),
                      avatar: const Icon(Icons.auto_awesome_rounded, size: 15, color: MsgStyle.bleu),
                      backgroundColor: MsgStyle.bleuPale,
                      side: BorderSide.none,
                      onDeleted: () => _basculerSource(s),
                    ),
                ],
              ),
            ),
          if ((_apercu?.nbSansEmail ?? 0) > 0)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 18, color: MsgStyle.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_apercu!.nbSansEmail} personne(s) sans adresse email ne peuvent pas être ajoutées.',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
            ),
          if (_erreurApercu != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(_erreurApercu!,
                  style: const TextStyle(fontSize: 12.5, color: MsgStyle.danger)),
            ),
          Expanded(
            child: membres.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.groups_rounded, size: 46, color: MsgStyle.bordure),
                          const SizedBox(height: 10),
                          Text(
                            _sources.isEmpty && _emails.isEmpty
                                ? 'Touchez une classe à gauche : ses membres apparaissent ici.'
                                : 'Aucun membre pour l’instant.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: MsgStyle.gris, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: membres.length,
                    itemBuilder: (context, i) {
                      final m = membres[i];
                      final retirable = _emails.contains(m.email);
                      return ListTile(
                        dense: true,
                        leading: AvatarPersonneMsg(email: m.email, nom: m.nom, taille: 34),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                m.nom,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                            ),
                            const SizedBox(width: 6),
                            PastilleRole(role: m.role, compact: true),
                          ],
                        ),
                        subtitle: Text(
                          m.via.join(' · '),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: MsgStyle.grisClair),
                        ),
                        trailing: retirable
                            ? IconButton(
                                tooltip: 'Retirer',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                color: MsgStyle.grisClair,
                                onPressed: () => _basculerPersonne(m.email),
                              )
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------- étape 2 : infos
  Widget _etapeInfos() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: AvatarGroupe(emoji: _emoji, couleur: _couleur, taille: 92)),
              const SizedBox(height: 22),
              TextField(
                controller: _nom,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: _champ('Nom du groupe', hint: 'Ex : Étudiants L2 Info'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _description,
                maxLength: 500,
                maxLines: 2,
                decoration: _champ('Description (facultatif)'),
              ),
              const SizedBox(height: 10),
              const Text('Couleur',
                  style: TextStyle(fontWeight: FontWeight.w800, color: MsgStyle.texte)),
              const SizedBox(height: 10),
              SelecteurCouleur(valeur: _couleur, onChange: (v) => setState(() => _couleur = v)),
              const SizedBox(height: 20),
              const Text('Emoji',
                  style: TextStyle(fontWeight: FontWeight.w800, color: MsgStyle.texte)),
              const SizedBox(height: 10),
              SelecteurEmoji(valeur: _emoji, onChange: (v) => setState(() => _emoji = v)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MsgStyle.bleuPale,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.group_rounded, color: MsgStyle.bleu, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${_apercu?.membres.length ?? 0} membre(s) + vous'
                        '${_sources.isNotEmpty ? ' · mis à jour automatiquement avec les classes' : ''}',
                        style: const TextStyle(fontSize: 13, color: MsgStyle.bleu),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------- pied
  Widget _pied() {
    final dernier = _edition || _etape == 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: Row(
        children: [
          if (_erreur != null)
            Expanded(
              child: Text(
                _erreur!,
                style: const TextStyle(color: MsgStyle.danger, fontSize: 13),
              ),
            )
          else
            const Spacer(),
          const SizedBox(width: 12),
          if (_etape == 1 && !_edition)
            TextButton(
              onPressed: _envoi ? null : () => setState(() => _etape = 0),
              child: const Text('Retour'),
            ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _envoi ? null : (dernier ? _valider : _suivant),
            style: FilledButton.styleFrom(
              backgroundColor: MsgStyle.bleu,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
            icon: _envoi
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Icon(dernier ? Icons.check_rounded : Icons.arrow_forward_rounded, size: 19),
            label: Text(
              _edition ? 'Enregistrer' : (dernier ? 'Créer le groupe' : 'Suivant'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bouton bascule « Étudiants (24) » : s'allume quand la règle est choisie.
class _PuceSource extends StatelessWidget {
  final String libelle;
  final int nombre;
  final IconData icone;
  final Color couleur;
  final bool actif;
  final VoidCallback onTap;

  const _PuceSource({
    required this.libelle,
    required this.nombre,
    required this.icone,
    required this.couleur,
    required this.actif,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final vide = nombre == 0;
    return Opacity(
      opacity: vide ? 0.45 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: vide ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: actif ? couleur : couleur.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: couleur.withValues(alpha: actif ? 1 : 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(actif ? Icons.check_rounded : icone, size: 17, color: actif ? Colors.white : couleur),
              const SizedBox(width: 7),
              Text(
                libelle,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: actif ? Colors.white : couleur,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                '$nombre',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: actif ? Colors.white.withValues(alpha: 0.9) : couleur.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================================
// Modifier le nom / l'apparence d'un groupe
// ======================================================================
class ModifierInfosDialog extends StatefulWidget {
  final Conversation conversation;

  const ModifierInfosDialog({super.key, required this.conversation});

  @override
  State<ModifierInfosDialog> createState() => _ModifierInfosDialogState();
}

class _ModifierInfosDialogState extends State<ModifierInfosDialog> {
  late final TextEditingController _nom;
  late final TextEditingController _description;
  late String _emoji;
  late String _couleur;
  bool _envoi = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    final c = widget.conversation;
    _nom = TextEditingController(text: c.nom);
    _description = TextEditingController(text: c.description ?? '');
    _emoji = (c.emoji != null && c.emoji!.isNotEmpty) ? c.emoji! : MsgStyle.emojisGroupe.first;
    _couleur = c.couleur ?? MsgStyle.couleursGroupe.first;
  }

  @override
  void dispose() {
    _nom.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final nom = _nom.text.trim();
    if (nom.isEmpty) {
      setState(() => _erreur = 'Le nom ne peut pas être vide.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final description = _description.text.trim();
      await context.read<MessengerViewModel>().modifierInfos(
            widget.conversation.id,
            nom: nom,
            description: description.isEmpty ? null : description,
            emoji: _emoji,
            couleur: _couleur,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Modifier le groupe',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              Center(child: AvatarGroupe(emoji: _emoji, couleur: _couleur, taille: 84)),
              const SizedBox(height: 18),
              TextField(controller: _nom, maxLength: 120, decoration: _champ('Nom du groupe')),
              const SizedBox(height: 6),
              TextField(
                controller: _description,
                maxLength: 500,
                maxLines: 2,
                decoration: _champ('Description (facultatif)'),
              ),
              const SizedBox(height: 8),
              SelecteurCouleur(valeur: _couleur, onChange: (v) => setState(() => _couleur = v)),
              const SizedBox(height: 16),
              SelecteurEmoji(valeur: _emoji, onChange: (v) => setState(() => _emoji = v)),
              if (_erreur != null) ...[
                const SizedBox(height: 12),
                Text(_erreur!, style: const TextStyle(color: MsgStyle.danger)),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _envoi ? null : () => Navigator.pop(context, false),
                    child: const Text('Annuler'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _envoi ? null : _enregistrer,
                    style: FilledButton.styleFrom(
                      backgroundColor: MsgStyle.bleu,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    ),
                    child: _envoi
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Enregistrer'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================================
// Message direct
// ======================================================================
class DirectDialog extends StatefulWidget {
  const DirectDialog({super.key});

  @override
  State<DirectDialog> createState() => _DirectDialogState();
}

class _DirectDialogState extends State<DirectDialog> {
  final TextEditingController _recherche = TextEditingController();
  String? _erreur;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await context.read<MessengerViewModel>().chargerAnnuaire(force: true);
      } catch (e) {
        if (mounted) setState(() => _erreur = '$e');
      }
    });
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _choisir(PersonneAnnuaire p) async {
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await context.read<MessengerViewModel>().ouvrirDirect(p.email);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MessengerViewModel>();
    final annuaire = vm.annuaire;
    final q = MsgStyle.sansAccents(_recherche.text.trim());
    final personnes = (annuaire?.personnes ?? const <PersonneAnnuaire>[])
        .where((p) =>
            p.email != vm.monEmail &&
            (q.isEmpty ||
                MsgStyle.sansAccents('${p.nom} ${p.email} ${p.nomClasse ?? ''}').contains(q)))
        .take(60)
        .toList();

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 620),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Message direct',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close_rounded, color: MsgStyle.gris),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                controller: _recherche,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Rechercher un professeur ou un étudiant',
                  hintStyle: const TextStyle(color: MsgStyle.grisClair, fontSize: 14),
                  prefixIcon: const Icon(Icons.search_rounded, color: MsgStyle.grisClair),
                  filled: true,
                  fillColor: MsgStyle.fond,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (_erreur != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(_erreur!, style: const TextStyle(color: MsgStyle.danger)),
              ),
            Expanded(
              child: annuaire == null
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
                  : personnes.isEmpty
                      ? const Center(
                          child: Text('Aucune personne trouvée',
                              style: TextStyle(color: MsgStyle.gris)),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                          itemCount: personnes.length,
                          itemBuilder: (context, i) {
                            final p = personnes[i];
                            return ListTile(
                              enabled: !_envoi,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              onTap: () => _choisir(p),
                              leading: AvatarPersonneMsg(email: p.email, nom: p.nom, taille: 42),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(p.nom,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                  const SizedBox(width: 8),
                                  PastilleRole(role: p.role, compact: true),
                                ],
                              ),
                              subtitle: Text(p.nomClasse ?? p.email,
                                  overflow: TextOverflow.ellipsis),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}