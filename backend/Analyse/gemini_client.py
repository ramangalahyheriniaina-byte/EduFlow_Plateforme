import json
import os

from dotenv import load_dotenv
from google import genai

load_dotenv()

# Modèle configurable (variable GEMINI_MODEL du fichier .env)
MODELE_PAR_DEFAUT = "gemini-2.5-flash"


def call_gemini(prompt: str):
    api_key = os.getenv("GEMINI_API_KEY")

    if not api_key:
        raise ValueError("GEMINI_API_KEY not found")

    client = genai.Client(api_key=api_key)

    response = client.models.generate_content(
        model=os.getenv("GEMINI_MODEL") or MODELE_PAR_DEFAUT,
        contents=prompt,
        config={
            "response_mime_type": "application/json",
            # Extraction : réponse déterministe, pas de créativité
            "temperature": 0,
        },
    )

    raw = (response.text or "").strip()

    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        print("Réponse brute :", raw)
        raise

    return data