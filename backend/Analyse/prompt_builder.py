def _consigne_niveau(niveau, niveaux):
    niveaux = [n for n in (niveaux or []) if n]

    if niveau:
        return (
            f'Les lignes ci-dessous appartiennent au niveau « {niveau} ».\n'
            "Toutes les matières que tu extrais appartiennent à ce niveau : "
            f'mets « {niveau} » dans le champ "niveau".'
        )

    if len(niveaux) > 1:
        liste = ", ".join(niveaux)
        return (
            f"Ce document couvre plusieurs niveaux : {liste}.\n"
            "Rattache chaque matière au niveau écrit dans les lignes. "
            'Si aucun niveau n\'est lisible dans ces lignes, laisse "niveau" vide.'
        )

    return (
        "Détecte le niveau à partir des lignes (ex: Licence 1, Master 2, Terminale) "
        'et indique-le dans le champ "niveau". Laisse-le vide s\'il n\'apparaît pas.'
    )


def create_block_prompt(lignes, niveau=None, niveaux=None):
    """
    Prompt d'EXTRACTION fidèle (et non de « modernisation ») : l'IA recopie
    l'intitulé et le volume horaire écrits dans le document, sans rien inventer.

    lignes : liste de lignes de texte du programme source.
    """
    data_text = "\n".join(str(ligne)[:300] for ligne in lignes)
    consigne = _consigne_niveau(niveau, niveaux)
    niveau_exemple = niveau or ""

    return f"""
Tu es un assistant d'extraction de programmes pédagogiques.

{consigne}

Extrais UNIQUEMENT les matières (UE) qui figurent dans les lignes fournies ci-dessous.

Règles :
- Recopie l'intitulé de chaque matière EXACTEMENT comme il est écrit (sans le reformuler, le traduire ou l'abréger).
- "total_hours" = le volume horaire écrit pour la matière, en heures (ex: "120 h" -> 120).
- Si le document n'indique que des crédits (ECTS), mets le nombre dans "credits" et laisse "total_hours" à 0.
- N'invente jamais une matière, un volume horaire ou un niveau.
- Ignore les en-têtes, les sous-totaux, les totaux, les coefficients, les dates et les signatures.
- Une matière apparaît une seule fois.
- Si ces lignes ne contiennent aucune matière, renvoie {{"niveau": "", "ues": []}}.
- Réponds STRICTEMENT en JSON valide, sans texte autour.

Format attendu :

{{
  "niveau": "{niveau_exemple}",
  "ues": [
    {{
      "niveau": "{niveau_exemple}",
      "ue_name": "",
      "total_hours": 0,
      "credits": 0
    }}
  ]
}}

Lignes du programme source :
{data_text}
"""